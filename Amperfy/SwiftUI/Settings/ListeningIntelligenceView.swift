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
    case noSkipHooks = "No-Skip"
    case mostListened = "Time"
    case rewound = "Rewinds"
    case mostSkipped = "Skipped"

    var id: String { rawValue }
  }

  @EnvironmentObject
  private var settings: Settings
  @Environment(AppThemeState.self)
  private var themeState
  @Environment(PlayerState.self)
  private var playerState

  @State
  private var selectedTab: LeaderboardTab = .noSkipHooks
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

  private var rules: [DiscoveredConditionalRule] {
    store.discoveredRules(limitPerKind: 5)
  }

  var body: some View {
    List {
      overviewSection

      smartAffinityBannerSection

      conditionalRulesSection

      timeOfDaySection

      leaderboardSection

      if !snapshot.recentEvents.isEmpty {
        recentSignalsSection
      }

      controlsSection
    }
    .navigationTitle("Listening Intelligence")
    .navigationBarTitleDisplayMode(.inline)
    .onAppear {
      exportURL = store.createExportFileURL()
    }
    .onChange(of: store.revision) { _, _ in
      exportURL = store.createExportFileURL()
    }
    .alert("Reset Listening Intelligence?", isPresented: $isShowingResetAlert) {
      Button("Cancel", role: .cancel) {}
      Button("Reset All Data", role: .destructive) {
        store.clearAll()
        exportURL = store.createExportFileURL()
      }
    } message: {
      Text("Clears all on-device listening retention profiles, transition rules, and behavioral logs for this account.")
    }
  }

  // MARK: - 1. Overview Bento Grid

  private var overviewSection: some View {
    Section {
      VStack(spacing: 10) {
        HStack(spacing: 10) {
          metricTile(
            title: "True Time Heard",
            value: ListeningIntelligenceStore.formatListeningDuration(snapshot.totalListenedSeconds),
            subtitle: "\(snapshot.totalTrackedPlays.formatted()) tracked plays",
            icon: "headphones",
            tint: themeState.accentColor
          )

          metricTile(
            title: "Avg Retention",
            value: snapshot.totalTrackedPlays > 0
              ? "\(Int((snapshot.overallAverageCompletion * 100).rounded()))%"
              : "—",
            subtitle: snapshot.totalTrackedPlays > 0
              ? "\(Int((snapshot.overallCompletionRate * 100).rounded()))% full finishes"
              : "No plays yet",
            icon: "chart.line.uptrend.xyaxis",
            tint: Color.green
          )
        }

        HStack(spacing: 10) {
          metricTile(
            title: "15s Hook Survival",
            value: snapshot.totalTrackedPlays > 0
              ? "\(Int((snapshot.overallFirst15sSurvivalRate * 100).rounded()))%"
              : "—",
            subtitle: snapshot.totalTrackedPlays > 0
              ? "\(Int((snapshot.overallEarlySkipRate * 100).rounded()))% early skips"
              : "Stayed past 0:15",
            icon: "bolt.heart.fill",
            tint: Color.orange
          )

          metricTile(
            title: "Rewinds & Loops",
            value: "\((snapshot.totalRewinds + snapshot.totalReplays).formatted())",
            subtitle: "\(snapshot.totalRewinds) rewinds · \(snapshot.totalReplays) replays",
            icon: "arrow.counterclockwise.circle.fill",
            tint: Color.purple
          )
        }

        if snapshot.totalListenedSeconds > 0 {
          let offlineFraction = min(
            max(snapshot.offlineListenedSeconds / max(snapshot.totalListenedSeconds, 1), 0),
            1
          )
          HStack(spacing: 8) {
            Image(systemName: "internaldrive")
              .font(.caption)
              .foregroundStyle(Color.secondary)
            Text("Downloaded \(Int((offlineFraction * 100).rounded()))%")
              .font(.caption.monospacedDigit())
              .foregroundStyle(Color.secondary)
            Spacer()
            Text("Streamed \(100 - Int((offlineFraction * 100).rounded()))%")
              .font(.caption.monospacedDigit())
              .foregroundStyle(Color.secondary)
            Image(systemName: "dot.radiowaves.left.and.right")
              .font(.caption)
              .foregroundStyle(Color.secondary)
          }
          .padding(.top, 2)
        }
      }
      .padding(.vertical, 4)
      .listRowInsets(EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 12))
      .listRowBackground(Color.clear)
    } footer: {
      Text("Scrubbing forward is excluded from True Time Heard. All behavioral recollection runs 100% locally on this device.")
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

  // MARK: - 2. Smart Affinity Activation Row

  private var smartAffinityBannerSection: some View {
    Section {
      let isSmartActive = settings.isAutoplayEnabled && settings.nonstopPlaybackMode == .smartAffinity
      HStack(spacing: 12) {
        Image(systemName: "sparkles")
          .font(.title3.weight(.semibold))
          .foregroundStyle(themeState.accentColor)
          .frame(width: 32)

        VStack(alignment: .leading, spacing: 2) {
          Text("Smart Affinity Autoplay")
            .font(.subheadline.weight(.semibold))
          Text(
            isSmartActive
              ? "Active — Nonstop Playback uses your retention & transition graph."
              : "Use learned 'if this, then that' retention rules to queue nonstop tracks."
          )
          .font(.caption)
          .foregroundStyle(Color.secondary)
        }

        Spacer(minLength: 8)

        if isSmartActive {
          Text("Active")
            .font(.caption.weight(.semibold))
            .foregroundStyle(themeState.accentColor)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(themeState.accentColor.opacity(0.15), in: Capsule())
        } else {
          Button("Enable") {
            AppHaptics.tap()
            settings.isAutoplayEnabled = true
            settings.nonstopPlaybackMode = .smartAffinity
          }
          .font(.caption.weight(.semibold))
          .buttonStyle(.borderedProminent)
        }
      }
      .padding(.vertical, 2)
    }
  }

  // MARK: - 3. "If This, Then That" Conditional Rules

  private var conditionalRulesSection: some View {
    Section {
      if rules.isEmpty {
        VStack(alignment: .leading, spacing: 6) {
          Label("Learning Your Transition Graph", systemImage: "point.3.connected.trianglepath.dotted")
            .font(.subheadline.weight(.semibold))
          Text("Play songs normally — as one song flows into the next, ReAmperfy discovers which song, artist, and genre sequences keep you listening versus trigger early skips.")
            .font(.caption)
            .foregroundStyle(Color.secondary)
        }
        .padding(.vertical, 6)
      } else {
        ForEach(rules) { rule in
          conditionalRuleRow(rule)
        }
      }
    } header: {
      Text("If This, Then That · Learned Rules")
    } footer: {
      if !rules.isEmpty {
        Text("Tap any Song → Song chain to play that sequence immediately.")
      }
    }
  }

  @ViewBuilder
  private func conditionalRuleRow(_ rule: DiscoveredConditionalRule) -> some View {
    switch rule.kind {
    case .songMomentum:
      Button {
        playSongTransitionPair(rule.edge)
      } label: {
        ruleCardContent(
          badgeText: "Song Chain",
          badgeIcon: "arrow.triangle.branch",
          badgeColor: themeState.accentColor,
          sourceName: rule.edge.sourceName,
          sourceSub: rule.edge.sourceSubtitle,
          targetName: rule.edge.targetName,
          targetSub: rule.edge.targetSubtitle,
          metricText: "\(Int((rule.retentionRate * 100).rounded()))% retained",
          detailText: liftSummary(rule: rule),
          isPositive: true,
          isPlayable: true
        )
      }
      .buttonStyle(.plain)

    case .artistMomentum:
      ruleCardContent(
        badgeText: "Artist Bridge",
        badgeIcon: "music.mic",
        badgeColor: Color.green,
        sourceName: rule.edge.sourceName,
        sourceSub: "",
        targetName: rule.edge.targetName,
        targetSub: "",
        metricText: "\(Int((rule.retentionRate * 100).rounded()))% retained",
        detailText: "\(rule.edge.count)× transitions",
        isPositive: true,
        isPlayable: false
      )

    case .genreBridge:
      ruleCardContent(
        badgeText: "Genre Flow",
        badgeIcon: "guitars",
        badgeColor: Color.teal,
        sourceName: rule.edge.sourceName,
        sourceSub: "",
        targetName: rule.edge.targetName,
        targetSub: "",
        metricText: "\(Int((rule.retentionRate * 100).rounded()))% retained",
        detailText: "\(rule.edge.count)× transitions",
        isPositive: true,
        isPlayable: false
      )

    case .skipTrigger:
      ruleCardContent(
        badgeText: "Skip Clash",
        badgeIcon: "forward.end.alt.fill",
        badgeColor: Color.orange,
        sourceName: rule.edge.sourceName,
        sourceSub: "",
        targetName: rule.edge.targetName,
        targetSub: "",
        metricText: "\(Int((rule.edge.earlySkipRate * 100).rounded()))% skipped",
        detailText: "Avoided after \(rule.edge.sourceName) (\(rule.edge.count)×)",
        isPositive: false,
        isPlayable: false
      )
    }
  }

  private func ruleCardContent(
    badgeText: String,
    badgeIcon: String,
    badgeColor: Color,
    sourceName: String,
    sourceSub: String,
    targetName: String,
    targetSub: String,
    metricText: String,
    detailText: String,
    isPositive: Bool,
    isPlayable: Bool
  ) -> some View {
    VStack(alignment: .leading, spacing: 6) {
      HStack(spacing: 6) {
        Label(badgeText, systemImage: badgeIcon)
          .font(.caption2.weight(.semibold))
          .foregroundStyle(badgeColor)
          .padding(.horizontal, 7)
          .padding(.vertical, 3)
          .background(badgeColor.opacity(0.14), in: Capsule())

        Spacer()

        Text(metricText)
          .font(.caption.weight(.bold).monospacedDigit())
          .foregroundStyle(isPositive ? Color.green : Color.orange)
      }

      HStack(alignment: .center, spacing: 8) {
        VStack(alignment: .leading, spacing: 1) {
          Text("If \(sourceName)")
            .font(.subheadline.weight(.medium))
            .foregroundStyle(Color.primary)
            .lineLimit(1)
          if !sourceSub.isEmpty {
            Text(sourceSub)
              .font(.caption2)
              .foregroundStyle(Color.secondary)
              .lineLimit(1)
          }
        }

        Image(systemName: "arrow.right")
          .font(.caption.weight(.bold))
          .foregroundStyle(Color.secondary)

        VStack(alignment: .leading, spacing: 1) {
          Text("Then \(targetName)")
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Color.primary)
            .lineLimit(1)
          if !targetSub.isEmpty {
            Text(targetSub)
              .font(.caption2)
              .foregroundStyle(Color.secondary)
              .lineLimit(1)
          }
        }

        Spacer(minLength: 4)

        if isPlayable {
          Image(systemName: "play.circle.fill")
            .font(.title3)
            .foregroundStyle(themeState.accentColor)
        }
      }

      Text(detailText)
        .font(.caption2)
        .foregroundStyle(Color.secondary)
    }
    .padding(.vertical, 4)
    .contentShape(Rectangle())
  }

  private func liftSummary(rule: DiscoveredConditionalRule) -> String {
    let liftPct = Int((rule.liftOverBaseline * 100).rounded())
    if liftPct >= 3 {
      return "+\(liftPct)% higher retention after \(rule.edge.sourceName) · \(rule.edge.count)×"
    }
    return "Observed \(rule.edge.count)× in sequence"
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
      context: PlayContext(name: "Momentum Chain", playables: [first, second])
    )
  }

  // MARK: - 4. Time-of-Day & 24-Hour Retention Strip

  private var timeOfDaySection: some View {
    Section("Time-of-Day Retention") {
      // 24-hour bar strip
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
            Text(summary.topArtist.map { "\(bucket.hoursLabel) · Top: \($0)" } ?? bucket.hoursLabel)
              .font(.caption)
              .foregroundStyle(Color.secondary)
              .lineLimit(1)
          }

          Spacer()

          if summary.plays > 0 {
            VStack(alignment: .trailing, spacing: 2) {
              Text("\(Int((summary.avgRetention * 100).rounded()))% retained")
                .font(.caption.weight(.semibold).monospacedDigit())
                .foregroundStyle(Color.primary)
              Text(ListeningIntelligenceStore.formatListeningDuration(summary.seconds))
                .font(.caption2.monospacedDigit())
                .foregroundStyle(Color.secondary)
            }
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

  // MARK: - 5. Song Behavioral Leaderboard

  private var leaderboardSection: some View {
    Section {
      Picker("Category", selection: $selectedTab) {
        ForEach(LeaderboardTab.allCases) { tab in
          Text(tab.rawValue).tag(tab)
        }
      }
      .pickerStyle(.segmented)
      .padding(.vertical, 2)

      let items = rankedSongs(for: selectedTab)
      if items.isEmpty {
        Text("No matching tracks recorded yet.")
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
    } header: {
      Text("Track Retention Leaderboard")
    }
  }

  private func rankedSongs(for tab: LeaderboardTab) -> [SongIntelligenceProfile] {
    let all = Array(snapshot.songProfiles.values)
    switch tab {
    case .noSkipHooks:
      let prior = snapshot.overallAverageCompletion
      return all
        .filter { $0.totalPlays >= 1 && $0.earlySkipRate < 0.5 }
        .sorted {
          let l = $0.smoothedRetention(priorMean: prior) + 0.03 * Double(min($0.completedCount, 6))
          let r = $1.smoothedRetention(priorMean: prior) + 0.03 * Double(min($1.completedCount, 6))
          return l > r
        }
        .prefix(12)
        .map { $0 }

    case .mostListened:
      return all
        .filter { $0.totalListenedSeconds > 0 }
        .sorted { $0.totalListenedSeconds > $1.totalListenedSeconds }
        .prefix(12)
        .map { $0 }

    case .rewound:
      return all
        .filter { ($0.rewindCount + $0.replayCount) > 0 }
        .sorted { ($0.rewindCount + $0.replayCount) > ($1.rewindCount + $1.replayCount) }
        .prefix(12)
        .map { $0 }

    case .mostSkipped:
      return all
        .filter { ($0.earlySkipCount + $0.midSkipCount) > 0 }
        .sorted {
          let l = Double($0.earlySkipCount) * 1.5 + Double($0.midSkipCount)
          let r = Double($1.earlySkipCount) * 1.5 + Double($1.midSkipCount)
          return l > r
        }
        .prefix(12)
        .map { $0 }
    }
  }

  @ViewBuilder
  private func leaderboardTrailingMetric(
    for prof: SongIntelligenceProfile,
    tab: LeaderboardTab
  ) -> some View {
    switch tab {
    case .noSkipHooks:
      VStack(alignment: .trailing, spacing: 2) {
        Text("\(Int((prof.averageCompletion * 100).rounded()))%")
          .font(.subheadline.weight(.bold).monospacedDigit())
          .foregroundStyle(Color.green)
        Text("\(prof.completedCount)/\(prof.totalPlays) full")
          .font(.caption2.monospacedDigit())
          .foregroundStyle(Color.secondary)
      }

    case .mostListened:
      VStack(alignment: .trailing, spacing: 2) {
        Text(ListeningIntelligenceStore.formatListeningDuration(prof.totalListenedSeconds))
          .font(.subheadline.weight(.bold).monospacedDigit())
          .foregroundStyle(Color.primary)
        Text("\(Int((prof.averageCompletion * 100).rounded()))% retained")
          .font(.caption2.monospacedDigit())
          .foregroundStyle(Color.secondary)
      }

    case .rewound:
      VStack(alignment: .trailing, spacing: 2) {
        Text("\(prof.rewindCount + prof.replayCount)×")
          .font(.subheadline.weight(.bold).monospacedDigit())
          .foregroundStyle(Color.purple)
        Text("\(prof.rewindCount) rw · \(prof.replayCount) loop")
          .font(.caption2.monospacedDigit())
          .foregroundStyle(Color.secondary)
      }

    case .mostSkipped:
      VStack(alignment: .trailing, spacing: 2) {
        Text("\(prof.earlySkipCount + prof.midSkipCount) skips")
          .font(.subheadline.weight(.bold).monospacedDigit())
          .foregroundStyle(Color.orange)
        if let avgSkip = prof.averageSkipTimestamp {
          Text("Avg @ \(ListeningIntelligenceStore.formatTimestamp(avgSkip))")
            .font(.caption2.monospacedDigit())
            .foregroundStyle(Color.secondary)
        }
      }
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

  // MARK: - 6. Recent Micro-Event Log (Glass-Box Transparency)

  private var recentSignalsSection: some View {
    Section("Recent Captured Signals") {
      ForEach(snapshot.recentEvents.prefix(10)) { event in
        HStack(spacing: 10) {
          Circle()
            .fill(outcomeColor(event.outcome))
            .frame(width: 8, height: 8)

          VStack(alignment: .leading, spacing: 2) {
            Text(event.title)
              .font(.subheadline.weight(.medium))
              .lineLimit(1)
            Text(eventSummarySubtitle(event))
              .font(.caption2)
              .foregroundStyle(Color.secondary)
              .lineLimit(1)
          }

          Spacer(minLength: 6)

          VStack(alignment: .trailing, spacing: 2) {
            Text("\(Int((event.completionRatio * 100).rounded()))%")
              .font(.caption.weight(.bold).monospacedDigit())
              .foregroundStyle(outcomeColor(event.outcome))
            Text(ListeningIntelligenceStore.formatListeningDuration(event.listenedSeconds))
              .font(.caption2.monospacedDigit())
              .foregroundStyle(Color.secondary)
          }
        }
      }
    }
  }

  private func outcomeColor(_ outcome: TrackPlayOutcome) -> Color {
    switch outcome {
    case .replayed: return Color.purple
    case .completed: return Color.green
    case .midSkip: return Color.yellow
    case .earlySkip: return Color.orange
    case .abandoned: return Color.secondary
    }
  }

  private func eventSummarySubtitle(_ event: ListeningEventRecord) -> String {
    var parts: [String] = [event.outcome.title, event.initiation.title, event.timeBucket.title]
    if let prev = event.precedingSongTitle, !prev.isEmpty {
      parts.append("after \(prev)")
    }
    return parts.joined(separator: " · ")
  }

  // MARK: - 7. Privacy & Export Controls

  private var controlsSection: some View {
    Section {
      Toggle("Collect Listening Intelligence", isOn: $settings.isListeningIntelligenceEnabled)

      if let exportURL {
        ShareLink(
          item: exportURL,
          preview: SharePreview("ReAmperfy Listening Intelligence JSON")
        ) {
          Label("Export Raw Intelligence JSON", systemImage: "square.and.arrow.up")
        }
      }

      Button(role: .destructive) {
        isShowingResetAlert = true
      } label: {
        Label("Reset Listening Intelligence", systemImage: "trash")
      }
      .disabled(snapshot.totalTrackedPlays == 0 && snapshot.recentEvents.isEmpty)
    } header: {
      Text("Privacy & Data Ownership")
    } footer: {
      Text("Zero external servers or analytics SDKs. Every retention ratio, skip timestamp, and transition rule lives exclusively in your local Application Support folder.")
    }
  }
}
