//
//  ListeningIntelligenceStore.swift
//  Amperfy
//
//  Created by ReAmperfy on 2026-12-07.
//
//  This program is free software: you can redistribute it and/or modify
//  it under the terms of the GNU General Public License as published by
//  the Free Software Foundation, either version 3 of the License, or
//  (at your option) any later version.
//

import AmperfyKit
import Foundation
import Observation
import UIKit

// MARK: - Behavioral Enums & Value Models

enum ListeningTimeBucket: String, CaseIterable, Codable, Identifiable, Sendable {
  case lateNight
  case morning
  case afternoon
  case evening

  var id: String { rawValue }

  var title: String {
    switch self {
    case .lateNight: "Late Night"
    case .morning: "Morning"
    case .afternoon: "Afternoon"
    case .evening: "Evening"
    }
  }

  var hoursLabel: String {
    switch self {
    case .lateNight: "12 AM – 6 AM"
    case .morning: "6 AM – 12 PM"
    case .afternoon: "12 PM – 6 PM"
    case .evening: "6 PM – 12 AM"
    }
  }

  var systemImage: String {
    switch self {
    case .lateNight: "moon.stars.fill"
    case .morning: "sunrise.fill"
    case .afternoon: "sun.max.fill"
    case .evening: "sunset.fill"
    }
  }

  static func from(date: Date = Date()) -> ListeningTimeBucket {
    let hour = Calendar.current.component(.hour, from: date)
    switch hour {
    case 0..<6: return .lateNight
    case 6..<12: return .morning
    case 12..<18: return .afternoon
    default: return .evening
    }
  }
}

enum PlayInitiationTrigger: String, Codable, Sendable {
  case intentionalSelection
  case userQueued
  case contextFlow
  case shuffleFlow
  case smartAutoplay

  var title: String {
    switch self {
    case .intentionalSelection: "Direct Tap"
    case .userQueued: "Queued Next"
    case .contextFlow: "Album / Playlist Flow"
    case .shuffleFlow: "Shuffle Flow"
    case .smartAutoplay: "Nonstop Autoplay"
    }
  }
}

enum TrackPlayOutcome: String, Codable, Sendable {
  case replayed
  case completed
  case midSkip
  case earlySkip
  case abandoned

  var title: String {
    switch self {
    case .replayed: "Replayed / Rewound"
    case .completed: "Completed"
    case .midSkip: "Partial Listen"
    case .earlySkip: "Early Skip"
    case .abandoned: "Stopped"
    }
  }
}

struct BucketRetentionCounter: Codable, Equatable, Sendable {
  var plays: Int = 0
  var listenedSeconds: Double = 0
  var completionSum: Double = 0
  var completedCount: Int = 0
  var earlySkipCount: Int = 0

  var averageCompletion: Double {
    guard plays > 0 else { return 0 }
    return completionSum / Double(plays)
  }
}

struct SongIntelligenceProfile: Codable, Equatable, Identifiable, Sendable {
  let songID: String
  var title: String
  var artistID: String
  var artistName: String
  var albumID: String
  var albumName: String
  var genreName: String
  var trackDuration: Double

  var totalPlays: Int = 0
  var totalListenedSeconds: Double = 0
  var completionRatioSum: Double = 0
  var rawRetentionRatioSum: Double = 0
  var completedCount: Int = 0
  var earlySkipCount: Int = 0
  var midSkipCount: Int = 0
  var rewindCount: Int = 0
  var replayCount: Int = 0
  var forwardSeekCount: Int = 0
  var first15sSurvivalCount: Int = 0
  var intentionalPlayCount: Int = 0
  var favoritedDuringPlayCount: Int = 0

  var skipTimestampSumSeconds: Double = 0
  var skipSampleCount: Int = 0

  var emaAffinity: Double = 0.5
  var lastPlayedAt: Date = Date()
  var timeBuckets: [String: BucketRetentionCounter] = [:]

  var id: String { songID }

  var averageCompletion: Double {
    guard totalPlays > 0 else { return 0 }
    return min(max(completionRatioSum / Double(totalPlays), 0), 1)
  }

  var averageRawRetention: Double {
    guard totalPlays > 0 else { return 0 }
    return max(rawRetentionRatioSum / Double(totalPlays), 0)
  }

  var first15sSurvivalRate: Double {
    guard totalPlays > 0 else { return 0 }
    return Double(first15sSurvivalCount) / Double(totalPlays)
  }

  var earlySkipRate: Double {
    guard totalPlays > 0 else { return 0 }
    return Double(earlySkipCount) / Double(totalPlays)
  }

  var completionRate: Double {
    guard totalPlays > 0 else { return 0 }
    return Double(completedCount) / Double(totalPlays)
  }

  var averageSkipTimestamp: Double? {
    guard skipSampleCount > 0 else { return nil }
    return skipTimestampSumSeconds / Double(skipSampleCount)
  }

  /// Bayesian-smoothed intrinsic retention estimate in [0, 1].
  func smoothedRetention(priorMean: Double = 0.62, priorWeight: Double = 2.0) -> Double {
    (completionRatioSum + priorWeight * priorMean) / (Double(totalPlays) + priorWeight)
  }

  func smoothedRetention(in bucket: ListeningTimeBucket, priorMean: Double = 0.62) -> Double {
    let counter = timeBuckets[bucket.rawValue] ?? BucketRetentionCounter()
    let base = smoothedRetention(priorMean: priorMean)
    return (counter.completionSum + 1.5 * base) / (Double(counter.plays) + 1.5)
  }

  var bestTimeBucket: (bucket: ListeningTimeBucket, counter: BucketRetentionCounter)? {
    var best: (ListeningTimeBucket, BucketRetentionCounter)?
    for bucket in ListeningTimeBucket.allCases {
      guard let counter = timeBuckets[bucket.rawValue], counter.plays >= 1 else { continue }
      if let current = best {
        let currentScore = current.1.averageCompletion * Double(min(current.1.plays, 5))
        let candidateScore = counter.averageCompletion * Double(min(counter.plays, 5))
        if candidateScore > currentScore {
          best = (bucket, counter)
        }
      } else {
        best = (bucket, counter)
      }
    }
    return best
  }
}

struct EntityIntelligenceProfile: Codable, Equatable, Identifiable, Sendable {
  let entityID: String
  var name: String
  var totalPlays: Int = 0
  var totalListenedSeconds: Double = 0
  var completionRatioSum: Double = 0
  var completedCount: Int = 0
  var earlySkipCount: Int = 0
  var rewindOrReplayCount: Int = 0
  var first15sSurvivalCount: Int = 0
  var lastPlayedAt: Date = Date()
  var timeBuckets: [String: BucketRetentionCounter] = [:]

  var id: String { entityID }

  var averageCompletion: Double {
    guard totalPlays > 0 else { return 0 }
    return min(max(completionRatioSum / Double(totalPlays), 0), 1)
  }

  var earlySkipRate: Double {
    guard totalPlays > 0 else { return 0 }
    return Double(earlySkipCount) / Double(totalPlays)
  }

  var first15sSurvivalRate: Double {
    guard totalPlays > 0 else { return 0 }
    return Double(first15sSurvivalCount) / Double(totalPlays)
  }

  func smoothedRetention(priorMean: Double = 0.62, priorWeight: Double = 2.5) -> Double {
    (completionRatioSum + priorWeight * priorMean) / (Double(totalPlays) + priorWeight)
  }

  var bestTimeBucket: (bucket: ListeningTimeBucket, counter: BucketRetentionCounter)? {
    var best: (ListeningTimeBucket, BucketRetentionCounter)?
    for bucket in ListeningTimeBucket.allCases {
      guard let counter = timeBuckets[bucket.rawValue], counter.plays >= 1 else { continue }
      if let current = best {
        if counter.averageCompletion > current.1.averageCompletion {
          best = (bucket, counter)
        }
      } else {
        best = (bucket, counter)
      }
    }
    return best
  }
}

/// Directed conditional behavioral edge: "Given user was engaged with `source`, what happened when `target` played next?"
struct TransitionEdge: Codable, Equatable, Identifiable, Sendable {
  let key: String
  let sourceID: String
  var sourceName: String
  var sourceSubtitle: String
  let targetID: String
  var targetName: String
  var targetSubtitle: String

  var count: Int = 0
  var nextCompletionSum: Double = 0
  var nextCompletedCount: Int = 0
  var nextEarlySkipCount: Int = 0
  var lastSeen: Date = Date()

  var id: String { key }

  var averageNextCompletion: Double {
    guard count > 0 else { return 0 }
    return min(max(nextCompletionSum / Double(count), 0), 1)
  }

  var earlySkipRate: Double {
    guard count > 0 else { return 0 }
    return Double(nextEarlySkipCount) / Double(count)
  }

  func smoothedNextRetention(priorMean: Double = 0.62, priorWeight: Double = 1.5) -> Double {
    (nextCompletionSum + priorWeight * priorMean) / (Double(count) + priorWeight)
  }
}

struct ListeningEventRecord: Codable, Equatable, Identifiable, Sendable {
  let id: UUID
  let timestamp: Date
  let songID: String
  let title: String
  let artistID: String
  let artistName: String
  let albumID: String
  let genreName: String
  let listenedSeconds: Double
  let trackDuration: Double
  let completionRatio: Double
  let rawRetentionRatio: Double
  let outcome: TrackPlayOutcome
  let initiation: PlayInitiationTrigger
  let timeBucket: ListeningTimeBucket
  let hourOfDay: Int
  let isWeekend: Bool
  let isOffline: Bool
  let isShuffle: Bool
  let rewindCount: Int
  let replayCount: Int
  let forwardSeekCount: Int
  let survivedFirst15s: Bool
  let sessionTrackIndex: Int
  let precedingSongID: String?
  let precedingSongTitle: String?
}

struct AccountIntelligenceSnapshot: Codable, Equatable, Sendable {
  var totalListenedSeconds: Double = 0
  var totalTrackedPlays: Int = 0
  var totalCompletedPlays: Int = 0
  var totalEarlySkips: Int = 0
  var totalMidSkips: Int = 0
  var totalRewinds: Int = 0
  var totalReplays: Int = 0
  var totalFirst15sSurvivals: Int = 0
  var completionRatioSum: Double = 0
  var offlineListenedSeconds: Double = 0
  var streamedListenedSeconds: Double = 0

  var songProfiles: [String: SongIntelligenceProfile] = [:]
  var artistProfiles: [String: EntityIntelligenceProfile] = [:]
  var genreProfiles: [String: EntityIntelligenceProfile] = [:]

  var songTransitions: [String: TransitionEdge] = [:]
  var artistTransitions: [String: TransitionEdge] = [:]
  var genreTransitions: [String: TransitionEdge] = [:]

  var dailyListenedSeconds: [String: Double] = [:]
  var hourlyCounters: [Int: BucketRetentionCounter] = [:]
  var recentEvents: [ListeningEventRecord] = []

  var overallAverageCompletion: Double {
    guard totalTrackedPlays > 0 else { return 0.62 }
    return min(max(completionRatioSum / Double(totalTrackedPlays), 0), 1)
  }

  var overallFirst15sSurvivalRate: Double {
    guard totalTrackedPlays > 0 else { return 0 }
    return Double(totalFirst15sSurvivals) / Double(totalTrackedPlays)
  }

  var overallCompletionRate: Double {
    guard totalTrackedPlays > 0 else { return 0 }
    return Double(totalCompletedPlays) / Double(totalTrackedPlays)
  }

  var overallEarlySkipRate: Double {
    guard totalTrackedPlays > 0 else { return 0 }
    return Double(totalEarlySkips) / Double(totalTrackedPlays)
  }
}

private struct IntelligenceDatabase: Codable, Sendable {
  var schemaVersion: Int = 1
  var accounts: [String: AccountIntelligenceSnapshot] = [:]
}

// MARK: - Summary DTOs for UI & MediaInfoSheet

struct AlbumIntelligenceSummary: Sendable {
  let trackedSongCount: Int
  let totalPlays: Int
  let totalListenedSeconds: Double
  let averageCompletion: Double
  let first15sSurvivalRate: Double
  let completedCount: Int
  let earlySkipCount: Int
  let rewindOrReplayCount: Int
  let topRetentionSongTitle: String?
  let mostSkippedSongTitle: String?
}

struct DiscoveredConditionalRule: Identifiable, Sendable {
  enum Kind: Sendable {
    case songMomentum
    case artistMomentum
    case genreBridge
    case skipTrigger
  }

  let id: String
  let kind: Kind
  let edge: TransitionEdge
  let retentionRate: Double
  let liftOverBaseline: Double
}

// MARK: - ListeningIntelligenceStore

@MainActor
@Observable
final class ListeningIntelligenceStore {
  static let shared = ListeningIntelligenceStore()

  private struct ActiveTrackSession {
    let accountIdent: String
    let songID: String
    let title: String
    let artistID: String
    let artistName: String
    let albumID: String
    let albumName: String
    let genreName: String
    var trackDuration: Double
    let startedAt: Date
    let initiation: PlayInitiationTrigger
    let timeBucket: ListeningTimeBucket
    let hourOfDay: Int
    let isWeekend: Bool
    let isOffline: Bool
    let isShuffle: Bool
    let sessionTrackIndex: Int

    var actualListenedSeconds: Double = 0
    var lastObservedElapsed: Double = 0
    var peakElapsedSeconds: Double = 0
    var rewindCount: Int = 0
    var replayCount: Int = 0
    var forwardSeekCount: Int = 0
    var favoritedDuringPlay: Bool = false
    var lastTickDate: Date = Date()
  }

  private struct CompletedTrackContext {
    let accountIdent: String
    let songID: String
    let songTitle: String
    let artistID: String
    let artistName: String
    let genreName: String
    let completionRatio: Double
    let wasEngaged: Bool
    let endedAt: Date
  }

  /// Incremented ONLY when an event commits or resets (never during 1s elapsed-time ticks).
  private(set) var revision: Int = 0

  @ObservationIgnored
  private var database = IntelligenceDatabase()
  @ObservationIgnored
  private var activeSession: ActiveTrackSession?
  @ObservationIgnored
  private var lastCompletedContext: CompletedTrackContext?
  @ObservationIgnored
  private var pendingInitiation: PlayInitiationTrigger?
  @ObservationIgnored
  private var pendingExplicitSkip = false
  @ObservationIgnored
  private var sessionTrackIndex = 0
  @ObservationIgnored
  private var lastAudioActivityDate: Date = .distantPast
  @ObservationIgnored
  private var recentSessionSongIDs: [String] = []
  @ObservationIgnored
  private var saveTask: Task<Void, Never>?

  private static let maxRecentEvents = 1500
  private static let maxTransitionEdges = 6000
  private static let sessionTimeoutSeconds: TimeInterval = 30 * 60
  private static let transitionWindowSeconds: TimeInterval = 20 * 60

  private static var storageURL: URL {
    let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
      ?? FileManager.default.temporaryDirectory
    try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
    return base.appendingPathComponent("reamperfy_listening_intelligence.json")
  }

  private init() {
    loadFromDiskAsync()
  }

  func prewarm() {
    // Triggers lazy singleton init early during MainShellView startup off the tap critical path.
  }

  var isCollectionEnabled: Bool {
    AppThemeState.shared?.isListeningIntelligenceEnabled
      ?? (UserDefaults.standard.object(forKey: AppSettingsBridge.listeningIntelligenceEnabledKey) as? Bool ?? true)
  }

  // MARK: - Intent & Transport Tagging (O(1), Zero View Churn)

  func markNextInitiation(_ trigger: PlayInitiationTrigger) {
    pendingInitiation = trigger
  }

  func markExplicitUserSkip() {
    pendingExplicitSkip = true
  }

  func markFavoritedDuringCurrentPlay() {
    activeSession?.favoritedDuringPlay = true
  }

  // MARK: - Real-Time Playback Lifecycle Hooks

  func handleTrackStarted(
    playable: AbstractPlayable?,
    elapsedTime: Double,
    duration: Double,
    isShuffle: Bool,
    isFromBeginning: Bool
  ) {
    guard isCollectionEnabled else {
      activeSession = nil
      pendingInitiation = nil
      pendingExplicitSkip = false
      return
    }

    let now = Date()
    guard let song = playable?.asSong else {
      // Transitioned to non-song (e.g. radio/podcast or nil) -> finalize any open song session
      finalizeActiveSession(wasExplicitSkip: pendingExplicitSkip, naturalAdvance: false, now: now)
      pendingExplicitSkip = false
      pendingInitiation = nil
      return
    }

    // Deduplicate back-to-back didStartPlayingFromBeginning + didStartPlaying notifications on the same track start
    if let existing = activeSession, existing.songID == song.id {
      if now.timeIntervalSince(existing.startedAt) < 1.8 && existing.actualListenedSeconds < 1.8 {
        activeSession?.trackDuration = max(existing.trackDuration, duration, Double(song.duration))
        pendingInitiation = nil
        pendingExplicitSkip = false
        return
      }
      if isFromBeginning && existing.actualListenedSeconds >= 10 {
        // Same song restarted after >=10s heard (Repeat-1 loop or Replay tap): commit previous play & count replay!
        activeSession?.replayCount += 1
        finalizeActiveSession(wasExplicitSkip: false, naturalAdvance: true, now: now)
      } else {
        // Simple resume after pause on the exact same song
        activeSession?.lastObservedElapsed = elapsedTime
        activeSession?.lastTickDate = now
        pendingInitiation = nil
        pendingExplicitSkip = false
        return
      }
    } else if activeSession != nil {
      let wasSkip = pendingExplicitSkip || (pendingInitiation == .intentionalSelection)
      finalizeActiveSession(wasExplicitSkip: wasSkip, naturalAdvance: !wasSkip, now: now)
    }

    if now.timeIntervalSince(lastAudioActivityDate) > Self.sessionTimeoutSeconds {
      sessionTrackIndex = 0
      lastCompletedContext = nil
      recentSessionSongIDs.removeAll()
    }
    lastAudioActivityDate = now
    sessionTrackIndex += 1

    let resolvedTrigger: PlayInitiationTrigger = {
      if let pending = pendingInitiation {
        return pending
      }
      return isShuffle ? .shuffleFlow : .contextFlow
    }()
    pendingInitiation = nil
    pendingExplicitSkip = false

    let accountIdent = song.account?.info.ident
      ?? AmperKit.shared.storage.settings.accounts.active?.ident
      ?? "default"
    let calendar = Calendar.current
    let weekday = calendar.component(.weekday, from: now)
    let isWeekend = (weekday == 1 || weekday == 7)
    let hour = calendar.component(.hour, from: now)
    let resolvedDuration = max(duration, Double(song.duration), 1.0)
    let isOffline = AmperKit.shared.storage.settings.user.isOfflineMode

    activeSession = ActiveTrackSession(
      accountIdent: accountIdent,
      songID: song.id,
      title: song.title,
      artistID: song.artist?.id ?? "",
      artistName: song.artist?.name ?? song.creatorName,
      albumID: song.album?.id ?? "",
      albumName: song.album?.name ?? "",
      genreName: song.genre?.name ?? song.album?.genre?.name ?? "",
      trackDuration: resolvedDuration,
      startedAt: now,
      initiation: resolvedTrigger,
      timeBucket: ListeningTimeBucket.from(date: now),
      hourOfDay: hour,
      isWeekend: isWeekend,
      isOffline: isOffline,
      isShuffle: isShuffle,
      sessionTrackIndex: sessionTrackIndex,
      actualListenedSeconds: 0,
      lastObservedElapsed: max(elapsedTime, 0),
      peakElapsedSeconds: max(elapsedTime, 0)
    )

    recentSessionSongIDs.append(song.id)
    if recentSessionSongIDs.count > 40 {
      recentSessionSongIDs.removeFirst(recentSessionSongIDs.count - 40)
    }
  }

  /// Called on `didElapsedTimeChange` (~1–2 Hz). Mutates ONLY `@ObservationIgnored` scalars — zero UI redraws!
  func handleElapsedTimeTick(elapsedTime: Double, duration: Double, playbackRate: Double) {
    guard isCollectionEnabled, var session = activeSession else { return }
    if duration > session.trackDuration {
      session.trackDuration = duration
    }
    let clampedElapsed = max(elapsedTime, 0)
    let delta = clampedElapsed - session.lastObservedElapsed
    let maxContinuousStep = max(2.8 * max(playbackRate, 1.0), 3.0)

    if delta > 0 && delta <= maxContinuousStep {
      session.actualListenedSeconds += delta
      lastAudioActivityDate = Date()
    } else if delta > 3.5 {
      // User scrubbed forward — do NOT inflate actualListenedSeconds
      session.forwardSeekCount += 1
    } else if delta < -3.0 {
      // User scrubbed backward or restarted track
      if clampedElapsed < 3.0 && session.lastObservedElapsed > 15.0 {
        session.replayCount += 1
      } else {
        session.rewindCount += 1
      }
    }

    if clampedElapsed > session.peakElapsedSeconds {
      session.peakElapsedSeconds = clampedElapsed
    }
    session.lastObservedElapsed = clampedElapsed
    session.lastTickDate = Date()
    activeSession = session
  }

  func handlePlaybackStopped() {
    guard activeSession != nil else { return }
    finalizeActiveSession(wasExplicitSkip: pendingExplicitSkip, naturalAdvance: false, now: Date())
    pendingExplicitSkip = false
  }

  func flushOnAppBackground() {
    // Persist any accumulated progress if the app is backgrounded/terminated after pause or stop
    if let session = activeSession, !AmperKit.shared.player.isPlaying, session.actualListenedSeconds >= 3.0 {
      finalizeActiveSession(wasExplicitSkip: false, naturalAdvance: false, now: Date())
    } else {
      scheduleSave(immediate: true)
    }
  }

  // MARK: - Finalize & Update Conditional Retention Graph

  private func finalizeActiveSession(wasExplicitSkip: Bool, naturalAdvance: Bool, now: Date) {
    guard let session = activeSession else { return }
    activeSession = nil

    let duration = max(session.trackDuration, 1.0)
    let listened = max(session.actualListenedSeconds, 0)

    // Ignore accidental <1.2s double-tap jitter unless user explicitly hit Next to skip
    if listened < 1.2 && !wasExplicitSkip {
      return
    }

    let rawRetention = min(listened / duration, 3.0)
    let completionRatio = min(rawRetention, 1.0)
    let survived15s = listened >= min(15.0, 0.5 * duration)

    let outcome: TrackPlayOutcome
    if session.replayCount > 0 || rawRetention >= 1.22 {
      outcome = .replayed
    } else if completionRatio >= 0.85 || (naturalAdvance && session.peakElapsedSeconds >= duration * 0.90 && listened >= duration * 0.65) {
      outcome = .completed
    } else if wasExplicitSkip || naturalAdvance {
      if listened < 15.0 && completionRatio < 0.25 {
        outcome = .earlySkip
      } else {
        outcome = .midSkip
      }
    } else {
      outcome = completionRatio >= 0.85 ? .completed : .abandoned
    }

    var snap = database.accounts[session.accountIdent] ?? AccountIntelligenceSnapshot()

    // 1. Account-wide totals
    snap.totalListenedSeconds += listened
    snap.totalTrackedPlays += 1
    snap.completionRatioSum += completionRatio
    if survived15s { snap.totalFirst15sSurvivals += 1 }
    snap.totalRewinds += session.rewindCount
    snap.totalReplays += session.replayCount
    if session.isOffline {
      snap.offlineListenedSeconds += listened
    } else {
      snap.streamedListenedSeconds += listened
    }

    switch outcome {
    case .replayed, .completed:
      snap.totalCompletedPlays += 1
    case .earlySkip:
      snap.totalEarlySkips += 1
    case .midSkip:
      snap.totalMidSkips += 1
    case .abandoned:
      break
    }

    // 2. Event affinity score in [-1.0, +1.5]
    let baseAffinity: Double = {
      switch outcome {
      case .earlySkip:
        return -0.85 + 0.45 * min(listened / 15.0, 1.0)
      case .midSkip:
        return -0.15 + 0.80 * completionRatio
      case .completed:
        return 0.85 + 0.12 * Double(min(session.rewindCount, 2))
      case .replayed:
        return 1.25
      case .abandoned:
        return 0.25 * completionRatio
      }
    }()
    let intentBonus = (session.initiation == .intentionalSelection ? 0.12 : 0)
      + (session.favoritedDuringPlay ? 0.18 : 0)
    let eventAffinity = min(max(baseAffinity + intentBonus, -1.0), 1.5)

    // 3. Per-Song Profile
    var songProf = snap.songProfiles[session.songID] ?? SongIntelligenceProfile(
      songID: session.songID,
      title: session.title,
      artistID: session.artistID,
      artistName: session.artistName,
      albumID: session.albumID,
      albumName: session.albumName,
      genreName: session.genreName,
      trackDuration: duration
    )
    songProf.title = session.title
    if !session.artistID.isEmpty { songProf.artistID = session.artistID }
    if !session.artistName.isEmpty { songProf.artistName = session.artistName }
    if !session.albumID.isEmpty { songProf.albumID = session.albumID }
    if !session.albumName.isEmpty { songProf.albumName = session.albumName }
    if !session.genreName.isEmpty { songProf.genreName = session.genreName }
    songProf.trackDuration = duration

    songProf.totalPlays += 1
    songProf.totalListenedSeconds += listened
    songProf.completionRatioSum += completionRatio
    songProf.rawRetentionRatioSum += rawRetention
    if outcome == .completed || outcome == .replayed { songProf.completedCount += 1 }
    if outcome == .earlySkip { songProf.earlySkipCount += 1 }
    if outcome == .midSkip { songProf.midSkipCount += 1 }
    songProf.rewindCount += session.rewindCount
    songProf.replayCount += session.replayCount
    songProf.forwardSeekCount += session.forwardSeekCount
    if survived15s { songProf.first15sSurvivalCount += 1 }
    if session.initiation == .intentionalSelection { songProf.intentionalPlayCount += 1 }
    if session.favoritedDuringPlay { songProf.favoritedDuringPlayCount += 1 }
    if outcome == .earlySkip || outcome == .midSkip {
      songProf.skipTimestampSumSeconds += session.lastObservedElapsed
      songProf.skipSampleCount += 1
    }
    let alpha = 0.28
    songProf.emaAffinity = (songProf.totalPlays == 1)
      ? eventAffinity
      : (1.0 - alpha) * songProf.emaAffinity + alpha * eventAffinity
    songProf.lastPlayedAt = now

    var songBucket = songProf.timeBuckets[session.timeBucket.rawValue] ?? BucketRetentionCounter()
    songBucket.plays += 1
    songBucket.listenedSeconds += listened
    songBucket.completionSum += completionRatio
    if outcome == .completed || outcome == .replayed { songBucket.completedCount += 1 }
    if outcome == .earlySkip { songBucket.earlySkipCount += 1 }
    songProf.timeBuckets[session.timeBucket.rawValue] = songBucket
    snap.songProfiles[session.songID] = songProf

    // 4. Per-Artist Profile
    let artistKey = session.artistID.isEmpty ? session.artistName : session.artistID
    if !artistKey.isEmpty {
      var artistProf = snap.artistProfiles[artistKey] ?? EntityIntelligenceProfile(
        entityID: artistKey,
        name: session.artistName.isEmpty ? artistKey : session.artistName
      )
      if !session.artistName.isEmpty { artistProf.name = session.artistName }
      artistProf.totalPlays += 1
      artistProf.totalListenedSeconds += listened
      artistProf.completionRatioSum += completionRatio
      if outcome == .completed || outcome == .replayed { artistProf.completedCount += 1 }
      if outcome == .earlySkip { artistProf.earlySkipCount += 1 }
      artistProf.rewindOrReplayCount += (session.rewindCount + session.replayCount)
      if survived15s { artistProf.first15sSurvivalCount += 1 }
      artistProf.lastPlayedAt = now

      var ab = artistProf.timeBuckets[session.timeBucket.rawValue] ?? BucketRetentionCounter()
      ab.plays += 1
      ab.listenedSeconds += listened
      ab.completionSum += completionRatio
      if outcome == .completed || outcome == .replayed { ab.completedCount += 1 }
      if outcome == .earlySkip { ab.earlySkipCount += 1 }
      artistProf.timeBuckets[session.timeBucket.rawValue] = ab
      snap.artistProfiles[artistKey] = artistProf
    }

    // 5. Per-Genre Profile
    let trimmedGenre = session.genreName.trimmingCharacters(in: .whitespacesAndNewlines)
    if !trimmedGenre.isEmpty {
      var genreProf = snap.genreProfiles[trimmedGenre] ?? EntityIntelligenceProfile(
        entityID: trimmedGenre,
        name: trimmedGenre
      )
      genreProf.totalPlays += 1
      genreProf.totalListenedSeconds += listened
      genreProf.completionRatioSum += completionRatio
      if outcome == .completed || outcome == .replayed { genreProf.completedCount += 1 }
      if outcome == .earlySkip { genreProf.earlySkipCount += 1 }
      genreProf.rewindOrReplayCount += (session.rewindCount + session.replayCount)
      if survived15s { genreProf.first15sSurvivalCount += 1 }
      genreProf.lastPlayedAt = now

      var gb = genreProf.timeBuckets[session.timeBucket.rawValue] ?? BucketRetentionCounter()
      gb.plays += 1
      gb.listenedSeconds += listened
      gb.completionSum += completionRatio
      if outcome == .completed || outcome == .replayed { gb.completedCount += 1 }
      if outcome == .earlySkip { gb.earlySkipCount += 1 }
      genreProf.timeBuckets[session.timeBucket.rawValue] = gb
      snap.genreProfiles[trimmedGenre] = genreProf
    }

    // 6. Temporal Histograms (Daily YYYY-MM-DD & 24-Hour Retention)
    let dayKey = Self.dayFormatter.string(from: session.startedAt)
    snap.dailyListenedSeconds[dayKey, default: 0] += listened
    if snap.dailyListenedSeconds.count > 400 {
      if let oldestKey = snap.dailyListenedSeconds.keys.sorted().first {
        snap.dailyListenedSeconds.removeValue(forKey: oldestKey)
      }
    }

    var hourCounter = snap.hourlyCounters[session.hourOfDay] ?? BucketRetentionCounter()
    hourCounter.plays += 1
    hourCounter.listenedSeconds += listened
    hourCounter.completionSum += completionRatio
    if outcome == .completed || outcome == .replayed { hourCounter.completedCount += 1 }
    if outcome == .earlySkip { hourCounter.earlySkipCount += 1 }
    snap.hourlyCounters[session.hourOfDay] = hourCounter

    // 7. Sequential "If This, Then That" Transition Edges
    var precedingSongIDForLog: String?
    var precedingSongTitleForLog: String?

    if let prev = lastCompletedContext,
       prev.accountIdent == session.accountIdent,
       prev.wasEngaged,
       session.startedAt.timeIntervalSince(prev.endedAt) <= Self.transitionWindowSeconds {
      precedingSongIDForLog = prev.songID
      precedingSongTitleForLog = prev.songTitle

      // Song A -> Song B
      if prev.songID != session.songID {
        let edgeKey = "\(prev.songID)->\(session.songID)"
        var edge = snap.songTransitions[edgeKey] ?? TransitionEdge(
          key: edgeKey,
          sourceID: prev.songID,
          sourceName: prev.songTitle,
          sourceSubtitle: prev.artistName,
          targetID: session.songID,
          targetName: session.title,
          targetSubtitle: session.artistName
        )
        edge.sourceName = prev.songTitle
        edge.targetName = session.title
        edge.count += 1
        edge.nextCompletionSum += completionRatio
        if outcome == .completed || outcome == .replayed { edge.nextCompletedCount += 1 }
        if outcome == .earlySkip { edge.nextEarlySkipCount += 1 }
        edge.lastSeen = now
        snap.songTransitions[edgeKey] = edge
      }

      // Artist X -> Artist Y
      let prevArtistKey = prev.artistID.isEmpty ? prev.artistName : prev.artistID
      if !prevArtistKey.isEmpty, !artistKey.isEmpty, prevArtistKey != artistKey {
        let aKey = "\(prevArtistKey)->\(artistKey)"
        var aEdge = snap.artistTransitions[aKey] ?? TransitionEdge(
          key: aKey,
          sourceID: prevArtistKey,
          sourceName: prev.artistName.isEmpty ? prevArtistKey : prev.artistName,
          sourceSubtitle: "",
          targetID: artistKey,
          targetName: session.artistName.isEmpty ? artistKey : session.artistName,
          targetSubtitle: ""
        )
        aEdge.count += 1
        aEdge.nextCompletionSum += completionRatio
        if outcome == .completed || outcome == .replayed { aEdge.nextCompletedCount += 1 }
        if outcome == .earlySkip { aEdge.nextEarlySkipCount += 1 }
        aEdge.lastSeen = now
        snap.artistTransitions[aKey] = aEdge
      }

      // Genre G1 -> Genre G2
      let prevGenre = prev.genreName.trimmingCharacters(in: .whitespacesAndNewlines)
      if !prevGenre.isEmpty, !trimmedGenre.isEmpty {
        let gKey = "\(prevGenre)->\(trimmedGenre)"
        var gEdge = snap.genreTransitions[gKey] ?? TransitionEdge(
          key: gKey,
          sourceID: prevGenre,
          sourceName: prevGenre,
          sourceSubtitle: "",
          targetID: trimmedGenre,
          targetName: trimmedGenre,
          targetSubtitle: ""
        )
        gEdge.count += 1
        gEdge.nextCompletionSum += completionRatio
        if outcome == .completed || outcome == .replayed { gEdge.nextCompletedCount += 1 }
        if outcome == .earlySkip { gEdge.nextEarlySkipCount += 1 }
        gEdge.lastSeen = now
        snap.genreTransitions[gKey] = gEdge
      }
    }

    // Prune transition map only if exceeding cap
    if snap.songTransitions.count > Self.maxTransitionEdges {
      let sortedKeys = snap.songTransitions.values
        .sorted { lhs, rhs in
          if lhs.count != rhs.count { return lhs.count < rhs.count }
          return lhs.lastSeen < rhs.lastSeen
        }
        .prefix(snap.songTransitions.count - Self.maxTransitionEdges)
        .map(\.key)
      for k in sortedKeys {
        snap.songTransitions.removeValue(forKey: k)
      }
    }

    // 8. Append bounded raw event log
    let record = ListeningEventRecord(
      id: UUID(),
      timestamp: session.startedAt,
      songID: session.songID,
      title: session.title,
      artistID: session.artistID,
      artistName: session.artistName,
      albumID: session.albumID,
      genreName: trimmedGenre,
      listenedSeconds: listened,
      trackDuration: duration,
      completionRatio: completionRatio,
      rawRetentionRatio: rawRetention,
      outcome: outcome,
      initiation: session.initiation,
      timeBucket: session.timeBucket,
      hourOfDay: session.hourOfDay,
      isWeekend: session.isWeekend,
      isOffline: session.isOffline,
      isShuffle: session.isShuffle,
      rewindCount: session.rewindCount,
      replayCount: session.replayCount,
      forwardSeekCount: session.forwardSeekCount,
      survivedFirst15s: survived15s,
      sessionTrackIndex: session.sessionTrackIndex,
      precedingSongID: precedingSongIDForLog,
      precedingSongTitle: precedingSongTitleForLog
    )
    snap.recentEvents.insert(record, at: 0)
    if snap.recentEvents.count > Self.maxRecentEvents {
      snap.recentEvents = Array(snap.recentEvents.prefix(Self.maxRecentEvents))
    }

    database.accounts[session.accountIdent] = snap

    // Update lastCompletedContext: a track counts as an engaged anchor if completion >= 45% or >= 45s listened
    let engaged = (completionRatio >= 0.45 || listened >= 45.0) && outcome != .earlySkip
    lastCompletedContext = CompletedTrackContext(
      accountIdent: session.accountIdent,
      songID: session.songID,
      songTitle: session.title,
      artistID: session.artistID,
      artistName: session.artistName,
      genreName: trimmedGenre,
      completionRatio: completionRatio,
      wasEngaged: engaged,
      endedAt: now
    )

    revision &+= 1
    scheduleSave(immediate: false)
  }

  // MARK: - Queries & Discovered Rules

  var activeAccountIdent: String {
    AmperKit.shared.storage.settings.accounts.active?.ident ?? "default"
  }

  func snapshot(for accountIdent: String? = nil) -> AccountIntelligenceSnapshot {
    _ = revision
    let ident = accountIdent ?? activeAccountIdent
    return database.accounts[ident] ?? AccountIntelligenceSnapshot()
  }

  func songProfile(songID: String, accountIdent: String? = nil) -> SongIntelligenceProfile? {
    _ = revision
    let ident = accountIdent ?? activeAccountIdent
    return database.accounts[ident]?.songProfiles[songID]
  }

  func artistProfile(artistID: String, artistName: String? = nil, accountIdent: String? = nil) -> EntityIntelligenceProfile? {
    _ = revision
    let ident = accountIdent ?? activeAccountIdent
    guard let snap = database.accounts[ident] else { return nil }
    if let direct = snap.artistProfiles[artistID] {
      return direct
    }
    if let artistName, let byName = snap.artistProfiles[artistName] {
      return byName
    }
    return nil
  }

  func albumSummary(albumID: String, accountIdent: String? = nil) -> AlbumIntelligenceSummary? {
    _ = revision
    guard !albumID.isEmpty else { return nil }
    let ident = accountIdent ?? activeAccountIdent
    guard let snap = database.accounts[ident] else { return nil }
    let matching = snap.songProfiles.values.filter { $0.albumID == albumID && $0.totalPlays > 0 }
    guard !matching.isEmpty else { return nil }

    var plays = 0
    var seconds: Double = 0
    var completionSum: Double = 0
    var survivals = 0
    var completions = 0
    var earlySkips = 0
    var rewinds = 0

    for prof in matching {
      plays += prof.totalPlays
      seconds += prof.totalListenedSeconds
      completionSum += prof.completionRatioSum
      survivals += prof.first15sSurvivalCount
      completions += prof.completedCount
      earlySkips += prof.earlySkipCount
      rewinds += (prof.rewindCount + prof.replayCount)
    }

    let topSong = matching
      .filter { $0.totalPlays >= 1 }
      .max { $0.smoothedRetention() < $1.smoothedRetention() }
    let skippedSong = matching
      .filter { $0.earlySkipCount >= 1 }
      .max { $0.earlySkipRate < $1.earlySkipRate }

    return AlbumIntelligenceSummary(
      trackedSongCount: matching.count,
      totalPlays: plays,
      totalListenedSeconds: seconds,
      averageCompletion: plays > 0 ? min(completionSum / Double(plays), 1.0) : 0,
      first15sSurvivalRate: plays > 0 ? Double(survivals) / Double(plays) : 0,
      completedCount: completions,
      earlySkipCount: earlySkips,
      rewindOrReplayCount: rewinds,
      topRetentionSongTitle: topSong?.title,
      mostSkippedSongTitle: skippedSong?.title
    )
  }

  func bestIncomingSongTransition(for songID: String, accountIdent: String? = nil) -> TransitionEdge? {
    let snap = snapshot(for: accountIdent)
    let prior = snap.overallAverageCompletion
    return snap.songTransitions.values
      .filter { $0.targetID == songID && $0.averageNextCompletion >= 0.65 }
      .max { $0.smoothedNextRetention(priorMean: prior) < $1.smoothedNextRetention(priorMean: prior) }
  }

  func bestOutgoingSongTransition(for songID: String, accountIdent: String? = nil) -> TransitionEdge? {
    let snap = snapshot(for: accountIdent)
    let prior = snap.overallAverageCompletion
    return snap.songTransitions.values
      .filter { $0.sourceID == songID && $0.averageNextCompletion >= 0.65 }
      .max { $0.smoothedNextRetention(priorMean: prior) < $1.smoothedNextRetention(priorMean: prior) }
  }

  func bestOutgoingArtistTransition(for artistID: String, accountIdent: String? = nil) -> TransitionEdge? {
    let snap = snapshot(for: accountIdent)
    let prior = snap.overallAverageCompletion
    return snap.artistTransitions.values
      .filter { $0.sourceID == artistID && $0.averageNextCompletion >= 0.65 }
      .max { $0.smoothedNextRetention(priorMean: prior) < $1.smoothedNextRetention(priorMean: prior) }
  }

  func discoveredRules(for accountIdent: String? = nil, limitPerKind: Int = 6) -> [DiscoveredConditionalRule] {
    let snap = snapshot(for: accountIdent)
    let prior = snap.overallAverageCompletion
    var results: [DiscoveredConditionalRule] = []

    // 1. Song -> Song Momentum Rules
    let songMomentum = snap.songTransitions.values
      .filter { $0.averageNextCompletion >= 0.72 && $0.earlySkipRate <= 0.25 }
      .sorted { lhs, rhs in
        let lScore = lhs.smoothedNextRetention(priorMean: prior) + 0.04 * Double(min(lhs.count, 6))
        let rScore = rhs.smoothedNextRetention(priorMean: prior) + 0.04 * Double(min(rhs.count, 6))
        return lScore > rScore
      }
      .prefix(limitPerKind)

    for edge in songMomentum {
      let targetBase = snap.songProfiles[edge.targetID]?.averageCompletion ?? prior
      results.append(
        DiscoveredConditionalRule(
          id: "song:\(edge.key)",
          kind: .songMomentum,
          edge: edge,
          retentionRate: edge.averageNextCompletion,
          liftOverBaseline: edge.averageNextCompletion - targetBase
        )
      )
    }

    // 2. Artist -> Artist Momentum Rules
    let artistMomentum = snap.artistTransitions.values
      .filter { $0.averageNextCompletion >= 0.72 && $0.earlySkipRate <= 0.25 }
      .sorted { lhs, rhs in
        let lScore = lhs.smoothedNextRetention(priorMean: prior) + 0.04 * Double(min(lhs.count, 8))
        let rScore = rhs.smoothedNextRetention(priorMean: prior) + 0.04 * Double(min(rhs.count, 8))
        return lScore > rScore
      }
      .prefix(limitPerKind)

    for edge in artistMomentum {
      let targetBase = snap.artistProfiles[edge.targetID]?.averageCompletion ?? prior
      results.append(
        DiscoveredConditionalRule(
          id: "artist:\(edge.key)",
          kind: .artistMomentum,
          edge: edge,
          retentionRate: edge.averageNextCompletion,
          liftOverBaseline: edge.averageNextCompletion - targetBase
        )
      )
    }

    // 3. Skip Triggers (Toxic Transitions that cause skips)
    let skipTriggers = snap.artistTransitions.values
      .filter { $0.nextEarlySkipCount >= 1 && $0.earlySkipRate >= 0.55 }
      .sorted { lhs, rhs in
        let lScore = lhs.earlySkipRate * Double(min(lhs.count, 6))
        let rScore = rhs.earlySkipRate * Double(min(rhs.count, 6))
        return lScore > rScore
      }
      .prefix(4)

    for edge in skipTriggers {
      results.append(
        DiscoveredConditionalRule(
          id: "skip:\(edge.key)",
          kind: .skipTrigger,
          edge: edge,
          retentionRate: edge.averageNextCompletion,
          liftOverBaseline: edge.averageNextCompletion - prior
        )
      )
    }

    return results
  }

  // MARK: - Smart Shuffle Queue Selector & Scorer

  /// Fast O(1) in-memory conditional affinity score for ranking already-queued tracks in Smart Shuffle.
  func candidateAffinityScore(
    for candidate: Song,
    after seedSong: Song?
  ) -> Double {
    let ident = seedSong?.account?.info.ident ?? candidate.account?.info.ident ?? activeAccountIdent
    let snap = database.accounts[ident] ?? AccountIntelligenceSnapshot()
    let prior = snap.overallAverageCompletion
    let nowBucket = ListeningTimeBucket.from(date: Date())

    let songProf = snap.songProfiles[candidate.id]
    let cArtistKey = (songProf?.artistID.isEmpty == false)
      ? (songProf?.artistID ?? "")
      : (candidate.artist?.id ?? candidate.creatorName)

    var rSong = prior
    var rArtist = snap.artistProfiles[cArtistKey]?.smoothedRetention(priorMean: prior) ?? prior
    var penalty: Double = 0

    if let seedSong {
      if let edge = snap.songTransitions["\(seedSong.id)->\(candidate.id)"] {
        rSong = edge.smoothedNextRetention(priorMean: prior)
        if edge.earlySkipRate >= 0.60 { penalty += 0.30 }
      }
      let seedArtistKey = seedSong.artist?.id ?? seedSong.creatorName
      if !seedArtistKey.isEmpty, !cArtistKey.isEmpty,
         let aEdge = snap.artistTransitions["\(seedArtistKey)->\(cArtistKey)"] {
        rArtist = aEdge.smoothedNextRetention(priorMean: prior)
        if aEdge.earlySkipRate >= 0.65 { penalty += 0.18 }
      }
    }

    let rTime = songProf?.smoothedRetention(in: nowBucket, priorMean: prior) ?? prior
    let intrinsic: Double = {
      guard let songProf else { return prior }
      let normalizedEMA = min(max((songProf.emaAffinity + 1.0) / 2.25, 0.0), 1.0)
      if songProf.totalPlays >= 3 && songProf.earlySkipRate >= 0.70 {
        penalty += 0.25
      }
      return 0.55 * songProf.smoothedRetention(priorMean: prior) + 0.45 * normalizedEMA
    }()

    if recentSessionSongIDs.suffix(15).contains(candidate.id) {
      penalty += 0.35
    }
    if candidate.isFavorite {
      penalty -= 0.06
    }

    return 0.34 * rSong + 0.24 * rArtist + 0.20 * rTime + 0.22 * intrinsic - penalty + Double.random(in: -0.04...0.06)
  }

  func selectSmartContinuation(
    after seedSong: Song,
    count: Int = 35
  ) -> [Song] {
    guard let account = seedSong.account
      ?? AmperKit.shared.storage.settings.accounts.active.map({
        AmperKit.shared.storage.main.library.getAccount(info: $0)
      })
    else { return [] }

    let library = AmperKit.shared.storage.main.library
    let isOffline = AmperKit.shared.storage.settings.user.isOfflineMode
    let snap = snapshot(for: account.info.ident)
    let prior = snap.overallAverageCompletion
    let nowBucket = ListeningTimeBucket.from(date: Date())

    var candidateMap: [String: Song] = [:]

    // 1. Pull direct learned Song A -> Song B targets
    let directTargets = snap.songTransitions.values
      .filter { $0.sourceID == seedSong.id && $0.earlySkipRate < 0.5 }
      .sorted { $0.smoothedNextRetention(priorMean: prior) > $1.smoothedNextRetention(priorMean: prior) }
      .prefix(15)

    for edge in directTargets {
      if let song = library.getSong(for: account, id: edge.targetID),
         song != seedSong,
         song.isAvailableToUser(),
         (!isOffline || song.isCached) {
        candidateMap[song.id] = song
      }
    }

    // 2. Pull high-affinity songs matching learned Artist A -> Artist B or TimeBucket affinity
    let seedArtistKey = seedSong.artist?.id ?? seedSong.creatorName
    let strongNextArtists = Set(
      snap.artistTransitions.values
        .filter { $0.sourceID == seedArtistKey && $0.averageNextCompletion >= 0.65 }
        .sorted { $0.smoothedNextRetention(priorMean: prior) > $1.smoothedNextRetention(priorMean: prior) }
        .prefix(8)
        .map(\.targetID)
    )

    let topLearnedSongs = snap.songProfiles.values
      .filter { prof in
        prof.songID != seedSong.id &&
          (strongNextArtists.contains(prof.artistID) ||
            prof.artistID == seedArtistKey ||
            prof.smoothedRetention(in: nowBucket, priorMean: prior) >= 0.72)
      }
      .sorted {
        $0.smoothedRetention(in: nowBucket, priorMean: prior) > $1.smoothedRetention(in: nowBucket, priorMean: prior)
      }
      .prefix(35)

    for prof in topLearnedSongs {
      if candidateMap[prof.songID] == nil,
         let song = library.getSong(for: account, id: prof.songID),
         song.isAvailableToUser(),
         (!isOffline || song.isCached) {
        candidateMap[song.id] = song
      }
    }

    // 3. Mix in O(count) random exploration candidates from the prewarmed FRC (zero full-table SQLite scan)
    let explorationPool = SongsLibraryPreloader.shared.sampleRandomSongs(
      account: account,
      excluding: seedSong,
      count: max(count, 24)
    )
    for song in explorationPool {
      if candidateMap[song.id] == nil {
        candidateMap[song.id] = song
      }
    }

    guard !candidateMap.isEmpty else { return [] }

    let seedGenre = (snap.songProfiles[seedSong.id]?.genreName ?? seedSong.genre?.name ?? "")
      .trimmingCharacters(in: .whitespacesAndNewlines)
    let recentSet = Set(recentSessionSongIDs.suffix(20))

    // 4. Score every candidate B given (seedSong A, current TimeBucket t) without faulting extra relationships
    var scored: [(song: Song, score: Double)] = []
    scored.reserveCapacity(candidateMap.count)

    for candidate in candidateMap.values {
      let songProf = snap.songProfiles[candidate.id]
      let cArtistKey = songProf?.artistID.isEmpty == false
        ? (songProf?.artistID ?? "")
        : (candidate.artist?.id ?? candidate.creatorName)
      let cGenre = (songProf?.genreName ?? "")
        .trimmingCharacters(in: .whitespacesAndNewlines)

      let songEdge = snap.songTransitions["\(seedSong.id)->\(candidate.id)"]
      let artistEdge = (!seedArtistKey.isEmpty && !cArtistKey.isEmpty)
        ? snap.artistTransitions["\(seedArtistKey)->\(cArtistKey)"]
        : nil
      let genreEdge = (!seedGenre.isEmpty && !cGenre.isEmpty)
        ? snap.genreTransitions["\(seedGenre)->\(cGenre)"]
        : nil
      let artistProf = !cArtistKey.isEmpty ? snap.artistProfiles[cArtistKey] : nil

      let rSongGivenA = songEdge?.smoothedNextRetention(priorMean: prior) ?? prior
      let rArtistGivenA: Double = {
        if let artistEdge {
          return artistEdge.smoothedNextRetention(priorMean: prior)
        }
        if !seedArtistKey.isEmpty && seedArtistKey == cArtistKey {
          return min(prior + 0.08, 0.92)
        }
        return artistProf?.smoothedRetention(priorMean: prior) ?? prior
      }()
      let rGenreGivenA: Double = {
        if let genreEdge {
          return genreEdge.smoothedNextRetention(priorMean: prior)
        }
        if !seedGenre.isEmpty && seedGenre == cGenre {
          return min(prior + 0.06, 0.90)
        }
        return prior
      }()
      let rTimeBucket = songProf?.smoothedRetention(in: nowBucket, priorMean: prior) ?? prior
      let intrinsic: Double = {
        guard let songProf else { return prior }
        let normalizedEMA = min(max((songProf.emaAffinity + 1.0) / 2.25, 0.0), 1.0)
        return 0.55 * songProf.smoothedRetention(priorMean: prior) + 0.45 * normalizedEMA
      }()

      // Penalize known toxic transitions or songs already played in the last 20 tracks
      var penalty: Double = 0
      if recentSet.contains(candidate.id) {
        penalty += 0.38
      }
      if let songEdge, songEdge.earlySkipRate >= 0.60 {
        penalty += 0.35
      }
      if let artistEdge, artistEdge.earlySkipRate >= 0.65 {
        penalty += 0.22
      }
      if let songProf, songProf.totalPlays >= 3, songProf.earlySkipRate >= 0.70 {
        penalty += 0.25
      }
      if candidate.isFavorite {
        penalty -= 0.05
      }

      // Controlled Thompson-style exploration jitter (±0.07) so the queue stays fresh
      let jitter = Double.random(in: -0.05...0.08)

      let totalScore =
        0.32 * rSongGivenA +
        0.22 * rArtistGivenA +
        0.14 * rGenreGivenA +
        0.18 * rTimeBucket +
        0.14 * intrinsic -
        penalty +
        jitter

      scored.append((candidate, totalScore))
    }

    scored.sort { $0.score > $1.score }
    return Array(scored.prefix(count).map(\.song))
  }

  // MARK: - Export & Reset

  func createExportFileURL(for accountIdent: String? = nil) -> URL? {
    let ident = accountIdent ?? activeAccountIdent
    let snap = snapshot(for: ident)
    let tempURL = FileManager.default.temporaryDirectory
      .appendingPathComponent("ReAmperfy-Listening-Intelligence.json")
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    encoder.dateEncodingStrategy = .iso8601
    guard let data = try? encoder.encode(snap) else { return nil }
    try? data.write(to: tempURL, options: .atomic)
    return tempURL
  }

  func clearAll(for accountIdent: String? = nil) {
    let ident = accountIdent ?? activeAccountIdent
    database.accounts.removeValue(forKey: ident)
    if activeSession?.accountIdent == ident {
      activeSession = nil
    }
    if lastCompletedContext?.accountIdent == ident {
      lastCompletedContext = nil
    }
    revision &+= 1
    scheduleSave(immediate: true)
  }

  // MARK: - Disk Persistence

  private static let dayFormatter: DateFormatter = {
    let df = DateFormatter()
    df.calendar = Calendar(identifier: .gregorian)
    df.locale = Locale(identifier: "en_US_POSIX")
    df.dateFormat = "yyyy-MM-dd"
    return df
  }()

  private func loadFromDiskAsync() {
    let url = Self.storageURL
    Task.detached(priority: .utility) {
      guard let data = try? Data(contentsOf: url),
            let decoded = try? JSONDecoder().decode(IntelligenceDatabase.self, from: data)
      else { return }
      await MainActor.run {
        let store = ListeningIntelligenceStore.shared
        // Merge if any session already wrote before async load completed
        if store.database.accounts.isEmpty {
          store.database = decoded
        } else {
          for (ident, diskSnap) in decoded.accounts where store.database.accounts[ident] == nil {
            store.database.accounts[ident] = diskSnap
          }
        }
        store.revision &+= 1
      }
    }
  }

  private func scheduleSave(immediate: Bool) {
    saveTask?.cancel()
    let snapshotCopy = database
    let url = Self.storageURL
    if immediate {
      Task.detached(priority: .utility) {
        if let data = try? JSONEncoder().encode(snapshotCopy) {
          try? data.write(to: url, options: .atomic)
        }
      }
      return
    }
    saveTask = Task { @MainActor in
      try? await Task.sleep(for: .milliseconds(600))
      guard !Task.isCancelled else { return }
      Task.detached(priority: .utility) {
        if let data = try? JSONEncoder().encode(snapshotCopy) {
          try? data.write(to: url, options: .atomic)
        }
      }
    }
  }
}

// MARK: - Duration Formatting Helpers

extension ListeningIntelligenceStore {
  static func formatListeningDuration(_ seconds: Double) -> String {
    let total = Int(max(seconds, 0).rounded())
    if total < 60 {
      return "\(total)s"
    }
    let hours = total / 3600
    let minutes = (total % 3600) / 60
    if hours == 0 {
      return "\(minutes)m"
    }
    if hours >= 100 {
      return "\(hours.formatted())h"
    }
    return minutes > 0 ? "\(hours)h \(minutes)m" : "\(hours)h"
  }

  static func formatTimestamp(_ seconds: Double) -> String {
    let total = Int(max(seconds, 0).rounded())
    let mins = total / 60
    let secs = total % 60
    return String(format: "%d:%02d", mins, secs)
  }
}
