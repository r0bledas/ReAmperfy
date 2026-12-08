//
//  PlayerState.swift
//  Amperfy
//
//  Created by ReAmperfy on 2026-12-03.
//
//  This program is free software: you can redistribute it and/or modify
//  it under the terms of the GNU General Public License as published by
//  the Free Software Foundation, either version 3 of the License, or
//  (at your option) any later version.
//

import AmperfyKit
import CoreMedia
import Foundation
import Observation
import UIKit

@MainActor
@Observable
final class PlayerState: NSObject, MusicPlayable {
  var player: PlayerFacade

  private(set) var currentlyPlaying: AbstractPlayable?
  private(set) var isPlaying = false
  private(set) var elapsedTime: Double = 0
  private(set) var duration: Double = 0
  private(set) var isShuffle = false
  private(set) var isSmartShuffleActive = false
  private(set) var repeatMode: RepeatMode = .off
  private(set) var playbackRate: PlaybackRate = .one
  private(set) var playerMode: PlayerMode = .music
  private(set) var contextName = ""
  private(set) var currentRadioNowPlaying: RadioNowPlayingInfo?
  private(set) var playType: PlayType?
  private(set) var activeStreamingBitrate: StreamingMaxBitratePreference?
  private(set) var activeTranscodingFormat: StreamingFormatPreference?
  private(set) var volume: Float = 1.0
  private(set) var isAutoplayEnabled = false
  private(set) var isFavorite = false
  private(set) var currentRating = 0

  private(set) var prevQueue: [AbstractPlayable] = []
  private(set) var userQueue: [AbstractPlayable] = []
  private(set) var nextQueue: [AbstractPlayable] = []

  private(set) var artworkRevision = 0
  private var isAppendingNonstop = false
  private var queueSyncTask: Task<Void, Never>?
  private var postStartTask: Task<Void, Never>?
  private var smartShuffleTask: Task<Void, Never>?
  private var smartInjectedSongIDs = Set<String>()
  private var pendingIsFromBeginning = false
  private var deferredQueueFiller: (() -> [AbstractPlayable])?
  var isLyricsActive = false {
    didSet {
      if isLyricsActive {
        currentLyricsTime = CMTime(seconds: elapsedTime, preferredTimescale: 1000)
      }
    }
  }
  private(set) var currentLyricsTime: CMTime = .zero

  init(player: PlayerFacade) {
    self.player = player
    super.init()
    player.addNotifier(notifier: self)
    syncAll()
    syncQueues()
  }

  func syncAll() {
    currentlyPlaying = player.currentlyPlaying
    isPlaying = player.isPlaying
    elapsedTime = player.elapsedTime
    duration = player.duration
    isShuffle = player.isShuffle
    if !isShuffle {
      isSmartShuffleActive = false
    }
    repeatMode = player.repeatMode
    playbackRate = player.playbackRate
    playerMode = player.playerMode
    contextName = player.contextName
    currentRadioNowPlaying = player.currentRadioNowPlaying
    playType = player.playType
    activeStreamingBitrate = player.activeStreamingBitrate
    activeTranscodingFormat = player.activeTranscodingFormat
    volume = player.volume
    isAutoplayEnabled = AmperKit.shared.storage.settings.user.isAutoplayEnabled
    isFavorite = player.currentlyPlaying?.isFavorite ?? false
    currentRating = player.currentlyPlaying?.rating ?? 0
  }

  func syncQueues() {
    queueSyncTask?.cancel()
    queueSyncTask = nil
    prevQueue = player.getAllPrevQueueItems()
    userQueue = player.getAllUserQueueItems()
    nextQueue = player.getAllNextQueueItems()
  }

  /// Coalesces multiple playlist/track-start notifications within the same frame into a single queue read.
  func scheduleQueueSync() {
    guard queueSyncTask == nil else { return }
    queueSyncTask = Task { @MainActor in
      await Task.yield()
      guard !Task.isCancelled else { return }
      self.queueSyncTask = nil
      self.prevQueue = self.player.getAllPrevQueueItems()
      self.userQueue = self.player.getAllUserQueueItems()
      self.nextQueue = self.player.getAllNextQueueItems()
    }
  }

  func setDeferredQueueFiller(_ filler: (() -> [AbstractPlayable])?) {
    deferredQueueFiller = filler
  }

  func refreshCurrentMetadata() {
    isFavorite = player.currentlyPlaying?.isFavorite ?? false
    currentRating = player.currentlyPlaying?.rating ?? 0
  }

  // MARK: - Computed Display Helpers

  var displayTitle: String {
    guard let playable = currentlyPlaying else {
      return playerMode == .music ? "Not Playing" : "No Podcast Playing"
    }
    if playable.isRadio, let radioInfo = currentRadioNowPlaying, !radioInfo.isEmpty {
      return radioInfo.title
    }
    return playable.title
  }

  var displaySubtitle: String {
    guard let playable = currentlyPlaying else {
      return ""
    }
    if playable.isRadio {
      if let radioInfo = currentRadioNowPlaying, !radioInfo.isEmpty {
        return radioInfo.artist.isEmpty ? playable.title : radioInfo.artist
      }
      return playable.title
    }
    return playable.creatorName
  }

  var displayAlbum: String? {
    guard let playable = currentlyPlaying else { return nil }
    if playable.isRadio {
      return playable.title
    }
    return playable.asSong?.album?.name
  }

  var isLiveRadio: Bool {
    currentlyPlaying?.isRadio ?? false
  }

  var isFavoritable: Bool {
    currentlyPlaying?.isFavoritable ?? false
  }

  var isRateable: Bool {
    currentlyPlaying?.isRateable ?? false
  }

  func audioQualitySummary(detailed: Bool) -> String? {
    guard let playable = currentlyPlaying else { return nil }
    var parts: [String] = []

    let sourceCodec = Self.normalizedCodecName(from: playable.fileContentType ?? playable.contentType)
    let transcodedCodec: String? = {
      guard playType == .stream,
            let format = activeTranscodingFormat,
            !format.shortInfo.isEmpty
      else { return nil }
      return format.shortInfo.uppercased()
    }()

    if let codec = transcodedCodec ?? sourceCodec {
      parts.append(codec)
    }

    if let playType {
      switch playType {
      case .cache:
        if playable.bitrate > 0 {
          let kbps = playable.bitrate >= 1000 ? playable.bitrate / 1000 : playable.bitrate
          parts.append("\(kbps) kbps")
        }
        if detailed {
          parts.append("Downloaded")
        }
      case .stream:
        if let bitrate = activeStreamingBitrate, bitrate != .noLimit {
          parts.append("\(bitrate.rawValue) kbps")
        } else if playable.bitrate > 0 {
          let kbps = playable.bitrate >= 1000 ? playable.bitrate / 1000 : playable.bitrate
          parts.append("\(kbps) kbps")
        }
        if detailed {
          parts.append("Stream")
        }
      }
    } else if playable.bitrate > 0 {
      let kbps = playable.bitrate >= 1000 ? playable.bitrate / 1000 : playable.bitrate
      parts.append("\(kbps) kbps")
    }

    return parts.isEmpty ? nil : parts.joined(separator: " · ")
  }

  var audioQualitySummary: String? {
    audioQualitySummary(detailed: AppThemeState.shared?.isShowFullAudioQualityDetails ?? false)
  }

  private static func normalizedCodecName(from mimeType: String?) -> String? {
    guard let mimeType, !mimeType.isEmpty else { return nil }
    let cleaned = mimeType
      .lowercased()
      .replacingOccurrences(of: "audio/", with: "")
      .replacingOccurrences(of: "x-", with: "")
      .trimmingCharacters(in: .whitespacesAndNewlines)
    guard !cleaned.isEmpty else { return nil }
    switch cleaned {
    case "mpeg", "mp3":
      return "MP3"
    case "mp4", "m4a", "aac", "aacp":
      return "AAC"
    case "flac":
      return "FLAC"
    case "alac":
      return "ALAC"
    case "ogg", "vorbis":
      return "OGG"
    case "opus":
      return "OPUS"
    case "wav", "wave":
      return "WAV"
    case "aiff", "aif":
      return "AIFF"
    default:
      return cleaned.uppercased()
    }
  }

  // MARK: - Transport Actions

  func togglePlayPause() {
    player.togglePlayPause()
    isPlaying = player.isPlaying
  }

  func playNext() {
    ListeningIntelligenceStore.shared.markExplicitUserSkip()
    player.playNext()
  }

  func playPreviousOrReplay() {
    player.playPreviousOrReplay()
  }

  func skipForward() {
    player.skipForward(interval: player.skipForwardInterval)
  }

  func skipBackward() {
    player.skipBackward(interval: player.skipBackwardInterval)
  }

  func seek(to seconds: Double) {
    elapsedTime = seconds
    if isLyricsActive {
      currentLyricsTime = CMTime(seconds: seconds, preferredTimescale: 1000)
    }
    player.seek(toSecond: seconds)
  }

  func toggleShuffle() {
    let smartAllowed = AppThemeState.shared?.isSmartShuffleEnabled ?? true
    if !isShuffle {
      // Tap 1: Off -> Legacy Shuffle
      isSmartShuffleActive = false
      player.toggleShuffle()
      isShuffle = player.isShuffle
      scheduleQueueSync()
    } else if !isSmartShuffleActive && smartAllowed {
      // Tap 2: Legacy Shuffle -> Smart Shuffle (only when Smart Shuffle toggle is enabled)
      isSmartShuffleActive = true
      scheduleSmartShuffleEnhancement()
    } else {
      // Tap 3 (or Tap 2 when Smart Shuffle toggle is disabled): -> Off
      smartShuffleTask?.cancel()
      removeSmartInjectedTracks()
      isSmartShuffleActive = false
      if player.isShuffle {
        player.toggleShuffle()
      }
      isShuffle = player.isShuffle
      scheduleQueueSync()
    }
  }

  func disableSmartShuffleIfNeeded() {
    guard isSmartShuffleActive else { return }
    smartShuffleTask?.cancel()
    removeSmartInjectedTracks()
    isSmartShuffleActive = false
    scheduleQueueSync()
  }

  private func scheduleSmartShuffleEnhancement() {
    smartShuffleTask?.cancel()
    smartShuffleTask = Task { @MainActor in
      try? await Task.sleep(for: .milliseconds(80))
      guard !Task.isCancelled, self.isSmartShuffleActive, self.isShuffle else { return }
      let seedSong = self.currentlyPlaying?.asSong
      let store = ListeningIntelligenceStore.shared

      // 1. Bubble the top 3 highest-affinity upcoming songs to the front of the shuffled queue
      let currentNext = self.player.getAllNextQueueItems()
      let windowCount = min(currentNext.count, 16)
      if windowCount >= 3 {
        var rankedIndices: [(index: Int, score: Double)] = []
        rankedIndices.reserveCapacity(windowCount)
        for idx in 0..<windowCount {
          if let song = currentNext[idx].asSong {
            rankedIndices.append((idx, store.candidateAffinityScore(for: song, after: seedSong)))
          }
        }
        rankedIndices.sort { $0.score > $1.score }
        let topPicks = Array(rankedIndices.prefix(3))
        // Move top picks into slots 0, 1, 2 adjusting indices for preceding moves
        var pickedOriginal: [Int] = []
        for (targetSlot, pick) in topPicks.enumerated() {
          var currentIdx = pick.index
          for earlier in pickedOriginal where earlier > pick.index {
            currentIdx += 1
          }
          if currentIdx != targetSlot, currentIdx < windowCount {
            self.player.movePlayable(
              from: PlayerIndex(queueType: .next, index: currentIdx),
              to: PlayerIndex(queueType: .next, index: targetSlot)
            )
          }
          pickedOriginal.append(pick.index)
        }
      }

      // 2. Weave in up to 4 smart-recommended library songs if not already queued
      if let seedSong {
        let existingIDs = Set(self.player.getAllNextQueueItems().map(\.id))
          .union(self.player.getAllUserQueueItems().map(\.id))
        let recs = store.selectSmartContinuation(after: seedSong, count: 8)
          .filter { !existingIDs.contains($0.id) }
          .prefix(4)
        if !recs.isEmpty {
          let recArray = Array(recs)
          for rec in recArray {
            self.smartInjectedSongIDs.insert(rec.id)
          }
          self.player.appendContextQueue(playables: recArray)
          // Interleave recommendations near positions 2, 5, 8, 11 of upcoming queue
          let updatedNext = self.player.getAllNextQueueItems()
          let targetSlots = [2, 5, 8, 11]
          for (offset, rec) in recArray.enumerated() where offset < targetSlots.count {
            let latest = self.player.getAllNextQueueItems()
            if let fromIdx = latest.lastIndex(where: { $0.id == rec.id }) {
              let destIdx = min(targetSlots[offset], max(latest.count - 1, 0))
              if fromIdx != destIdx {
                self.player.movePlayable(
                  from: PlayerIndex(queueType: .next, index: fromIdx),
                  to: PlayerIndex(queueType: .next, index: destIdx)
                )
              }
            }
          }
          _ = updatedNext
        }
      }
      self.scheduleQueueSync()
    }
  }

  private func removeSmartInjectedTracks() {
    guard !smartInjectedSongIDs.isEmpty else { return }
    let items = player.getAllNextQueueItems()
    for idx in items.indices.reversed() where smartInjectedSongIDs.contains(items[idx].id) {
      player.removePlayable(at: PlayerIndex(queueType: .next, index: idx))
    }
    smartInjectedSongIDs.removeAll()
  }

  func cycleRepeatMode() {
    player.setRepeatMode(player.repeatMode.nextMode)
    repeatMode = player.repeatMode
  }

  func setRepeatMode(_ mode: RepeatMode) {
    player.setRepeatMode(mode)
    repeatMode = player.repeatMode
  }

  func setPlaybackRate(_ rate: PlaybackRate) {
    player.setPlaybackRate(rate)
    playbackRate = player.playbackRate
  }

  func togglePlayerMode() {
    player.setPlayerMode(player.playerMode.nextMode)
    syncAll()
    syncQueues()
  }

  func setPlayerMode(_ mode: PlayerMode) {
    player.setPlayerMode(mode)
    syncAll()
    syncQueues()
  }

  func toggleAutoplay() {
    AmperKit.shared.storage.settings.user.isAutoplayEnabled.toggle()
    isAutoplayEnabled = AmperKit.shared.storage.settings.user.isAutoplayEnabled
  }

  func setVolume(_ newVolume: Float) {
    player.volume = newVolume
    volume = player.volume
  }

  func play(context: PlayContext) {
    smartShuffleTask?.cancel()
    isSmartShuffleActive = false
    smartInjectedSongIDs.removeAll()
    ListeningIntelligenceStore.shared.markNextInitiation(.intentionalSelection)
    player.play(context: context)
  }

  func playShuffled(context: PlayContext) {
    smartShuffleTask?.cancel()
    isSmartShuffleActive = false
    smartInjectedSongIDs.removeAll()
    ListeningIntelligenceStore.shared.markNextInitiation(.shuffleFlow)
    player.playShuffled(context: context)
  }

  func play(
    playerIndex: PlayerIndex,
    initiation: PlayInitiationTrigger = .intentionalSelection
  ) {
    ListeningIntelligenceStore.shared.markNextInitiation(initiation)
    player.play(playerIndex: playerIndex)
  }

  func removePlayable(at index: PlayerIndex) {
    player.removePlayable(at: index)
    syncQueues()
  }

  func movePlayable(from: PlayerIndex, to: PlayerIndex) {
    player.movePlayable(from: from, to: to)
    syncQueues()
  }

  func clearUserQueue() {
    player.clearUserQueue()
    syncQueues()
  }

  func clearContextQueue() {
    deferredQueueFiller = nil
    player.clearContextQueue()
    syncAll()
    syncQueues()
  }

  func clearQueues() {
    deferredQueueFiller = nil
    player.clearQueues()
    syncAll()
    syncQueues()
  }

  func toggleCurrentFavorite() async {
    guard let playable = currentlyPlaying,
          playable.isFavoritable,
          let account = playable.account,
          AmperKit.shared.storage.settings.user.isOnlineMode
    else { return }
    do {
      try await playable.remoteToggleFavorite(
        syncer: AmperKit.shared.getMeta(account.info).librarySyncer
      )
      isFavorite = playable.isFavorite
      if isFavorite {
        ListeningIntelligenceStore.shared.markFavoritedDuringCurrentPlay()
      }
      AppThemeState.shared?.notifyEntityMutation()
      Haptics.light.vibrate(isHapticsEnabled: AmperKit.shared.storage.settings.user.isHapticsEnabled)
    } catch {
      AmperKit.shared.eventLogger.report(topic: "Toggle Favorite", error: error, displayPopup: false)
      NoticeCenter.shared.show(title: "Couldn't update favorite", style: .error)
    }
  }

  func setCurrentRating(_ rating: Int) async {
    guard let song = currentlyPlaying?.asSong,
          let account = song.account,
          AmperKit.shared.storage.settings.user.isOnlineMode
    else { return }
    do {
      try await AmperKit.shared.getMeta(account.info).librarySyncer.setRating(
        song: song,
        rating: rating
      )
      currentRating = song.rating
      AppThemeState.shared?.notifyEntityMutation()
      Haptics.light.vibrate(isHapticsEnabled: AmperKit.shared.storage.settings.user.isHapticsEnabled)
    } catch {
      AmperKit.shared.eventLogger.report(topic: "Song Rating", error: error, displayPopup: false)
      NoticeCenter.shared.show(title: "Couldn't update rating", style: .error)
    }
  }

  // MARK: - MusicPlayable

  func didStartPlayingFromBeginning() {
    syncAll()
    scheduleQueueSync()
    schedulePostStartWork(isFromBeginning: true)
  }

  func didStartPlaying() {
    syncAll()
    scheduleQueueSync()
    schedulePostStartWork(isFromBeginning: false)
  }

  private func schedulePostStartWork(isFromBeginning: Bool) {
    pendingIsFromBeginning = pendingIsFromBeginning || isFromBeginning
    postStartTask?.cancel()
    postStartTask = Task { @MainActor in
      try? await Task.sleep(for: .milliseconds(160))
      guard !Task.isCancelled else { return }
      let fromBeginning = self.pendingIsFromBeginning
      self.pendingIsFromBeginning = false
      let playable = self.currentlyPlaying
      ListeningIntelligenceStore.shared.handleTrackStarted(
        playable: playable,
        elapsedTime: self.elapsedTime,
        duration: self.duration,
        isShuffle: self.isShuffle,
        isFromBeginning: fromBeginning
      )
      if let song = playable?.asSong {
        PlayHistoryStore.shared.record(song: song)
      }
      self.prewarmCurrentArtworkPalette()
      self.topUpDeferredQueueIfNeeded()
      self.ensureNonstopQueueIfNeeded()
    }
  }

  private func topUpDeferredQueueIfNeeded() {
    guard nextQueue.count <= 6, let filler = deferredQueueFiller else { return }
    let batch = filler()
    if batch.isEmpty {
      deferredQueueFiller = nil
    } else {
      player.appendContextQueue(playables: batch)
      scheduleQueueSync()
    }
  }

  private func prewarmCurrentArtworkPalette() {
    guard let playable = currentlyPlaying else { return }
    let accounts = AmperKit.shared.storage.settings.accounts
    let pref: ArtworkDisplayPreference
    if let accountInfo = playable.account?.info {
      pref = accounts.getSetting(accountInfo).read.artworkDisplayPreference
    } else {
      pref = accounts.activeSetting.read.artworkDisplayPreference
    }
    let path = playable.imagePath(setting: pref) ?? playable.asSong?.album?.imagePath(setting: pref)
    guard let path else { return }
    let needsPalette = ArtworkImageCache.shared.cachedPalette(for: path) == nil
    let needsDetail = ArtworkImageCache.shared.cachedImage(for: path, tier: .detail) == nil
    guard needsPalette || needsDetail else { return }
    Task { @MainActor in
      if needsDetail {
        _ = await ArtworkImageCache.shared.loadImage(at: path, tier: .detail)
      }
      if needsPalette {
        _ = await ArtworkImageCache.shared.palette(for: path)
      }
    }
  }

  private func ensureNonstopQueueIfNeeded() {
    let wantsAutoplay = isAutoplayEnabled || isSmartShuffleActive
    guard wantsAutoplay,
          playerMode == .music,
          !isLiveRadio,
          nextQueue.isEmpty,
          userQueue.isEmpty,
          !isAppendingNonstop,
          let currentSong = currentlyPlaying?.asSong
    else { return }

    let mode: NonstopPlaybackMode = isSmartShuffleActive
      ? .smartAffinity
      : (AppThemeState.shared?.nonstopPlaybackMode ?? .relatedSongs)
    let isOffline = AmperKit.shared.storage.settings.user.isOfflineMode
    guard mode == .smartAffinity || mode == .wholeLibrary || isOffline else { return }

    isAppendingNonstop = true
    Task { @MainActor in
      defer { self.isAppendingNonstop = false }
      await EntityActionCoordinator.appendNonstopContinuation(
        for: currentSong,
        mode: mode,
        playerState: self
      )
    }
  }

  func didPause() {
    isPlaying = false
  }

  func didStopPlaying() {
    ListeningIntelligenceStore.shared.handlePlaybackStopped()
    syncAll()
    syncQueues()
  }

  func didElapsedTimeChange() {
    elapsedTime = player.elapsedTime
    duration = player.duration
    ListeningIntelligenceStore.shared.handleElapsedTimeTick(
      elapsedTime: elapsedTime,
      duration: duration,
      playbackRate: playbackRate.asDouble
    )
  }

  func didLyricsTimeChange(time: CMTime) {
    guard isLyricsActive else { return }
    currentLyricsTime = time
  }

  func didPlaylistChange() {
    scheduleQueueSync()
    contextName = player.contextName
    playerMode = player.playerMode
  }

  func didArtworkChange() {
    artworkRevision &+= 1
  }

  func didNowPlayingInfoChange() {
    currentRadioNowPlaying = player.currentRadioNowPlaying
  }

  func didShuffleChange() {
    isShuffle = player.isShuffle
    if !isShuffle {
      isSmartShuffleActive = false
    }
    scheduleQueueSync()
  }

  func didRepeatChange() {
    repeatMode = player.repeatMode
  }

  func didPlaybackRateChange() {
    playbackRate = player.playbackRate
  }
}
