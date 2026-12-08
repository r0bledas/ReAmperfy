//
//  ListeningIntelligenceView.swift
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
import SwiftUI

struct ListeningIntelligenceView: View {
  private enum LeaderboardTab: String, CaseIterable, Identifiable {
    case favorites = "Favorites"
    case mostPlayed = "Time"
    case replayed = "Replayed"
    case skipped = "Skipped"

    var id: String { rawValue }
  }

  @EnvironmentObject
  private var settings: Settings
  @Environment(AppThemeState.self)
  private var themeState
  @Environment(PlayerState.self)
  private var playerState

  @State
  private var selectedTab: LeaderboardTab = .favorites
  @State
  private var exportURL: URL?
  @State
  private var isShowingResetAlert = false

  private var store: ListeningIntelligenceStore {
    ListeningIntelligenceStore.shared
  }

  private var snapshot: AccountIntelligenceSnapshot {
    store.snapshot()
  }

  private var backToBackPairings: [DiscoveredConditionalRule] {
    store.discoveredRules(limitPerKind: 4)
      .filter { $0.kind == .songMomentum || $0.kind == .artistMomentum }
  }

  var body: some View {
    List {
      overviewSection

      smartShuffleSection

      if !backToBackPairings.isEmpty {
        backToBackSection
      }

      timeOfDaySection

      leaderboardSection

      controlsSection
    }
    .navigationTitle("Listening Activity")
    .navigationBarTitleDisplayMode(.inline)
    .alert("Clear Listening Activity?", isPresented: $isShowingResetAlert) {
      Button("Cancel", role: .cancel) {}
      Button("Clear Activity", role: .destructive) {
        store.clearAll()
        exportURL = nil
      }
    } message: {
      Text("This clears your listening history stats and resets Smart Shuffle personalization on this device.")
    }
  }

  // MARK: - 1. Overview Bento Grid

  private var overviewSection: some View {
    Section {
      VStack(spacing: 10) {
        HStack(spacing: 10) {
          metricTile(
            title: "Listening Time",
            value: ListeningIntelligenceStore.formatListeningDuration(snapshot.totalListenedSeconds),
            subtitle: "\(snapshot.totalTrackedPlays.formatted()) plays",
            icon: "headphones",
            tint: themeState.accentColor
          )

          metricTile(
            title: "Completion",
            value: snapshot.totalTrackedPlays > 0
              ? "\(Int((snapshot.overallAverageCompletion * 100).rounded()))%"
              : "—",
            subtitle: snapshot.totalTrackedPlays > 0
              ? "\(Int((snapshot.overallCompletionRate * 100).rounded()))% finished"
              : "No plays yet",
            icon: "checkmark.circle.fill",
            tint: Color.green
          )
        }

        HStack(spacing: 10) {
          metricTile(
            title: "Kept Playing",
            value: snapshot.totalTrackedPlays > 0
              ? "\(Int((snapshot.overallFirst15sSurvivalRate * 100).rounded()))%"
              : "—",
            subtitle: snapshot.totalTrackedPlays > 0
              ? "\(Int((snapshot.overallEarlySkipRate * 100).rounded()))% skipped"
              : "Past intro",
            icon: "play.fill",
            tint: Color.orange
          )

          metricTile(
            title: "Replays",
            value: "\((snapshot.totalRewinds + snapshot.totalReplays).formatted())",
            subtitle: "Rewinds & loops",
            icon: "repeat",
            tint: Color.purple
          )
        }
      }
      .padding(.vertical, 4)
      .listRowInsets(EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 12))
      .listRowBackground(Color.clear)
    }
  }

  private func metricTile(
    title: String,
    value: String,
    subtitle: String,
    icon: String,
    tint: Color
  ) -> some View {
    VStack(alignment: .leading, spacing: 6) {
      HStack(spacing: 6) {
        Image(systemName: icon)
          .font(.caption.weight(.semibold))
          .foregroundStyle(tint)
        Text(title)
          .font(.caption.weight(.medium))
          .foregroundStyle(Color.secondary)
          .lineLimit(1)
      }

      Text(value)
        .font(.title2.weight(.bold).monospacedDigit())
        .foregroundStyle(Color.primary)
        .lineLimit(1)
        .minimumScaleFactor(0.75)

      Text(subtitle)
        .font(.caption2)
        .foregroundStyle(Color.secondary)
        .lineLimit(1)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(12)
    .background(
      Color(.secondarySystemGroupedBackground),
      in: RoundedRectangle(cornerRadius: 14, style: .continuous)
    )
  }

  // MARK: - 2. Smart Shuffle Row

  private var smartShuffleSection: some View {
    Section {
      let isSmartActive = settings.isAutoplayEnabled && settings.nonstopPlaybackMode == .smartAffinity
      HStack(spacing: 12) {
        Image(systemName: "sparkles")
          .font(.title3.weight(.semibold))
          .foregroundStyle(themeState.accentColor)
          .frame(width: 30)

        VStack(alignment: .leading, spacing: 2) {
          Text("Smart Shuffle")
            .font(.subheadline.weight(.semibold))
          Text(
            isSmartActive
              ? "Adapting your autoplay queue to your taste."
              : "Queues songs you're likeliest to enjoy next."
          )
          .font(.caption)
          .foregroundStyle(Color.secondary)
        }

        Spacer(minLength: 8)

        Toggle(
          "",
          isOn: Binding(
            get: { isSmartActive },
            set: { enabled in
              AppHaptics.tap()
              if enabled {
                settings.nonstopPlaybackMode = .smartAffinity
                settings.isAutoplayEnabled = true
              } else {
                settings.isAutoplayEnabled = false
              }
            }
          )
        )
        .labelsHidden()
      }
      .padding(.vertical, 2)
    }
  }

  // MARK: - 3. Played Back-to-Back

  private var backToBackSection: some View {
    Section("Played Back-to-Back") {
      ForEach(backToBackPairings) { rule in
        if rule.kind == .songMomentum {
          Button {
            playSongTransitionPair(rule.edge)
          } label: {
            pairingRow(
              sourceName: rule.edge.sourceName,
              targetName: rule.edge.targetName,
              subtitle: rule.edge.targetSubtitle,
              retentionRate: rule.retentionRate,
              isPlayable: true
            )
          }
          .buttonStyle(.plain)
        } else {
          pairingRow(
            sourceName: rule.edge.sourceName,
            targetName: rule.edge.targetName,
            subtitle: "Artists",
            retentionRate: rule.retentionRate,
            isPlayable: false
          )
        }
      }
    }
  }

  private func pairingRow(
    sourceName: String,
    targetName: String,
    subtitle: String,
    retentionRate: Double,
    isPlayable: Bool
  ) -> some View {
    HStack(spacing: 10) {
      VStack(alignment: .leading, spacing: 3) {
        HStack(spacing: 6) {
          Text(sourceName)
            .font(.subheadline.weight(.medium))
            .foregroundStyle(Color.primary)
            .lineLimit(1)
          Image(systemName: "arrow.right")
            .font(.caption2.weight(.bold))
            .foregroundStyle(Color.secondary)
          Text(targetName)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Color.primary)
            .lineLimit(1)
        }

        if !subtitle.isEmpty {
          Text(subtitle)
            .font(.caption)
            .foregroundStyle(Color.secondary)
            .lineLimit(1)
        }
      }

      Spacer(minLength: 6)

      Text("\(Int((retentionRate * 100).rounded()))%")
        .font(.caption.weight(.semibold).monospacedDigit())
        .foregroundStyle(Color.secondary)

      if isPlayable {
        Image(systemName: "play.circle.fill")
          .font(.title3)
          .foregroundStyle(themeState.accentColor)
      }
    }
    .padding(.vertical, 2)
    .contentShape(Rectangle())
  }

  private func playSongTransitionPair(_ edge: TransitionEdge) {
    guard let accountInfo = AmperKit.shared.storage.settings.accounts.active else { return }
    let library = AmperKit.shared.storage.main.library
    let account = library.getAccount(info: accountInfo)
    guard let first = library.getSong(for: account, id: edge.sourceID),
          let second = library.getSong(for: account, id: edge.targetID)
    else {
      NoticeCenter.shared.show(title: "Songs not available locally", style: .info)
      return
    }
    AppHaptics.tap()
    playerState.play(
      context: PlayContext(name: "Smart Shuffle", playables: [first, second])
    )
  }

  // MARK: - 4. Time of Day

  private var timeOfDaySection: some View {
    Section("By Time of Day") {
      let maxHourSeconds = max(
        (0..<24).compactMap { snapshot.hourlyCounters[$0]?.listenedSeconds }.max() ?? 1,
        1
      )
      VStack(alignment: .leading, spacing: 6) {
        HStack(alignment: .bottom, spacing: 3) {
          ForEach(0..<24, id: \.self) { hour in
            let counter = snapshot.hourlyCounters[hour] ?? BucketRetentionCounter()
            let heightFraction = counter.listenedSeconds > 0
              ? max(counter.listenedSeconds / maxHourSeconds, 0.14)
              : 0.06
            let retentionOpacity = counter.plays > 0
              ? max(0.35, min(counter.averageCompletion, 1.0))
              : 0.15
            Capsule()
              .fill(
                counter.plays > 0
                  ? themeState.accentColor.opacity(retentionOpacity)
                  : Color.secondary.opacity(0.18)
              )
              .frame(maxWidth: .infinity)
              .frame(height: CGFloat(52.0 * heightFraction))
          }
        }
        .frame(height: 54, alignment: .bottom)

        HStack {
          Text("12a")
          Spacer()
          Text("6a")
          Spacer()
          Text("12p")
          Spacer()
          Text("6p")
          Spacer()
          Text("11p")
        }
        .font(.caption2.monospacedDigit())
        .foregroundStyle(Color.secondary)
      }
      .padding(.vertical, 4)

      ForEach(ListeningTimeBucket.allCases) { bucket in
        let summary = bucketAggregate(for: bucket)
        HStack(spacing: 12) {
          Image(systemName: bucket.systemImage)
            .font(.subheadline)
            .foregroundStyle(themeState.accentColor)
            .frame(width: 24)

          VStack(alignment: .leading, spacing: 2) {
            Text(bucket.title)
              .font(.subheadline.weight(.medium))
            Text(summary.topArtist ?? bucket.hoursLabel)
              .font(.caption)
              .foregroundStyle(Color.secondary)
              .lineLimit(1)
          }

          Spacer()

          if summary.plays > 0 {
            Text(ListeningIntelligenceStore.formatListeningDuration(summary.seconds))
              .font(.subheadline.monospacedDigit())
              .foregroundStyle(Color.secondary)
          } else {
            Text("—")
              .font(.caption)
              .foregroundStyle(Color.secondary)
          }
        }
      }
    }
  }

  private func bucketAggregate(
    for bucket: ListeningTimeBucket
  ) -> (plays: Int, seconds: Double, avgRetention: Double, topArtist: String?) {
    var plays = 0
    var seconds: Double = 0
    var completionSum: Double = 0

    for song in snapshot.songProfiles.values {
      if let c = song.timeBuckets[bucket.rawValue] {
        plays += c.plays
        seconds += c.listenedSeconds
        completionSum += c.completionSum
      }
    }

    var bestArtist: String?
    var bestArtistScore: Double = 0
    for artist in snapshot.artistProfiles.values {
      if let c = artist.timeBuckets[bucket.rawValue], c.plays > 0 {
        let score = c.listenedSeconds * max(c.averageCompletion, 0.25)
        if score > bestArtistScore {
          bestArtistScore = score
          bestArtist = artist.name
        }
      }
    }

    let avg = plays > 0 ? min(completionSum / Double(plays), 1.0) : 0
    return (plays, seconds, avg, bestArtist)
  }

  // MARK: - 5. Top Tracks

  private var leaderboardSection: some View {
    Section("Top Tracks") {
      Picker("Filter", selection: $selectedTab) {
        ForEach(LeaderboardTab.allCases) { tab in
          Text(tab.rawValue).tag(tab)
        }
      }
      .pickerStyle(.segmented)
      .padding(.vertical, 2)

      let items = rankedSongs(for: selectedTab)
      if items.isEmpty {
        Text("No songs recorded here yet.")
          .font(.caption)
          .foregroundStyle(Color.secondary)
          .padding(.vertical, 6)
      } else {
        ForEach(Array(items.enumerated()), id: \.element.id) { idx, prof in
          Button {
            playSingleTrackedSong(prof.songID)
          } label: {
            HStack(spacing: 10) {
              Text("\(idx + 1)")
                .font(.caption.weight(.bold).monospacedDigit())
                .foregroundStyle(Color.secondary)
                .frame(width: 20, alignment: .leading)

              VStack(alignment: .leading, spacing: 2) {
                Text(prof.title)
                  .font(.subheadline.weight(.medium))
                  .foregroundStyle(Color.primary)
                  .lineLimit(1)
                Text(prof.artistName)
                  .font(.caption)
                  .foregroundStyle(Color.secondary)
                  .lineLimit(1)
              }

              Spacer(minLength: 8)

              leaderboardTrailingMetric(for: prof, tab: selectedTab)
            }
            .contentShape(Rectangle())
          }
          .buttonStyle(.plain)
        }
      }
    }
  }

  private func rankedSongs(for tab: LeaderboardTab) -> [SongIntelligenceProfile] {
    let all = Array(snapshot.songProfiles.values)
    switch tab {
    case .favorites:
      let prior = snapshot.overallAverageCompletion
      return all
        .filter { $0.totalPlays >= 1 && $0.earlySkipRate < 0.5 }
        .sorted {
          let l = $0.smoothedRetention(priorMean: prior) + 0.03 * Double(min($0.completedCount, 6))
          let r = $1.smoothedRetention(priorMean: prior) + 0.03 * Double(min($1.completedCount, 6))
          return l > r
        }
        .prefix(10)
        .map { $0 }

    case .mostPlayed:
      return all
        .filter { $0.totalListenedSeconds > 0 }
        .sorted { $0.totalListenedSeconds > $1.totalListenedSeconds }
        .prefix(10)
        .map { $0 }

    case .replayed:
      return all
        .filter { ($0.rewindCount + $0.replayCount) > 0 }
        .sorted { ($0.rewindCount + $0.replayCount) > ($1.rewindCount + $1.replayCount) }
        .prefix(10)
        .map { $0 }

    case .skipped:
      return all
        .filter { ($0.earlySkipCount + $0.midSkipCount) > 0 }
        .sorted {
          let l = Double($0.earlySkipCount) * 1.5 + Double($0.midSkipCount)
          let r = Double($1.earlySkipCount) * 1.5 + Double($1.midSkipCount)
          return l > r
        }
        .prefix(10)
        .map { $0 }
    }
  }

  @ViewBuilder
  private func leaderboardTrailingMetric(
    for prof: SongIntelligenceProfile,
    tab: LeaderboardTab
  ) -> some View {
    switch tab {
    case .favorites:
      Text("\(Int((prof.averageCompletion * 100).rounded()))%")
        .font(.subheadline.weight(.semibold).monospacedDigit())
        .foregroundStyle(Color.secondary)

    case .mostPlayed:
      Text(ListeningIntelligenceStore.formatListeningDuration(prof.totalListenedSeconds))
        .font(.subheadline.weight(.semibold).monospacedDigit())
        .foregroundStyle(Color.secondary)

    case .replayed:
      Text("\(prof.rewindCount + prof.replayCount)×")
        .font(.subheadline.weight(.semibold).monospacedDigit())
        .foregroundStyle(Color.secondary)

    case .skipped:
      Text("\(prof.earlySkipCount + prof.midSkipCount)×")
        .font(.subheadline.weight(.semibold).monospacedDigit())
        .foregroundStyle(Color.secondary)
    }
  }

  private func playSingleTrackedSong(_ songID: String) {
    guard let accountInfo = AmperKit.shared.storage.settings.accounts.active else { return }
    let library = AmperKit.shared.storage.main.library
    let account = library.getAccount(info: accountInfo)
    guard let song = library.getSong(for: account, id: songID) else {
      NoticeCenter.shared.show(title: "Song not available locally", style: .info)
      return
    }
    AppHaptics.tap()
    EntityActionCoordinator.play(container: song, playerState: playerState)
  }

  // MARK: - 6. Controls

  private var controlsSection: some View {
    Section {
      Toggle("Track Listening Activity", isOn: $settings.isListeningIntelligenceEnabled)

      if let exportURL {
        ShareLink(
          item: exportURL,
          preview: SharePreview("Listening Activity")
        ) {
          Label("Share Exported File", systemImage: "square.and.arrow.up")
        }
      } else {
        Button {
          exportURL = store.createExportFileURL()
        } label: {
          Label("Export Activity", systemImage: "square.and.arrow.up")
        }
        .disabled(snapshot.totalTrackedPlays == 0)
      }

      Button(role: .destructive) {
        isShowingResetAlert = true
      } label: {
        Label("Clear Activity", systemImage: "trash")
      }
      .disabled(snapshot.totalTrackedPlays == 0 && snapshot.recentEvents.isEmpty)
    }
  }
}
