//
//  QueuePlayerView.swift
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
import SwiftUI

struct QueuePlayerView: View {
  var artworkNamespace: Namespace.ID?

  @Environment(PlayerState.self)
  private var playerState
  @Environment(AppThemeState.self)
  private var themeState
  @State
  private var editMode: EditMode = .inactive
  @State
  private var didScrollToCurrent = false

  var body: some View {
    ScrollViewReader { proxy in
      List {
        // Canonical History above Now Playing (oldest at top -> most recent right above Now Playing)
        if !playerState.prevQueue.isEmpty {
          Section {
            ForEach(Array(playerState.prevQueue.enumerated()), id: \.offset) { idx, item in
              queueRow(item: item) {
                playerState.play(playerIndex: PlayerIndex(queueType: .prev, index: idx))
              }
            }
            .onDelete { offsets in
              for idx in offsets.sorted(by: >) {
                playerState.removePlayable(at: PlayerIndex(queueType: .prev, index: idx))
              }
            }
          } header: {
            Text("Previously Played")
              .foregroundStyle(.secondary)
          }
        }

        if let current = playerState.currentlyPlaying {
          Section {
            HStack(spacing: 12) {
              Group {
                if let ns = artworkNamespace {
                  EntityArtworkView(entity: current, cornerRadius: 8)
                    .matchedGeometryEffect(id: "nowPlayingArtwork", in: ns)
                } else {
                  EntityArtworkView(entity: current, cornerRadius: 8)
                }
              }
              .frame(width: 48, height: 48)

              VStack(alignment: .leading, spacing: 2) {
                Text(playerState.displayTitle)
                  .font(.subheadline.weight(.semibold))
                  .lineLimit(1)
                Text(playerState.displaySubtitle)
                  .font(.caption)
                  .foregroundStyle(.secondary)
                  .lineLimit(1)
              }
              Spacer()
              NowPlayingIndicatorView(isPlaying: playerState.isPlaying, color: .white)
                .frame(width: 18, height: 18)
            }
            .padding(.vertical, 2)
            .listRowBackground(Color.clear)
            .id("nowPlayingSection")
          } header: {
            HStack {
              Text("Now Playing")
                .foregroundStyle(.secondary)
              Spacer()
              if !playerState.userQueue.isEmpty || !playerState.nextQueue.isEmpty {
                Button(editMode == .active ? "Done" : "Reorder") {
                  withAnimation {
                    editMode = editMode == .active ? .inactive : .active
                  }
                }
                .font(.caption.weight(.semibold))
              }
            }
          }
        }

        // Clean icon-only Shuffle / Repeat / Autoplay pill bar (zero text truncation)
        if playerState.playerMode == .music {
          Section {
            HStack(spacing: 10) {
              if themeState.isPlayerShuffleButtonEnabled {
                modePillButton(
                  icon: "shuffle",
                  isActive: playerState.isShuffle,
                  accessibilityLabel: playerState.isShuffle ? "Shuffle On" : "Shuffle Off"
                ) {
                  Haptics.light.vibrate(isHapticsEnabled: themeState.isHapticsEnabled)
                  playerState.toggleShuffle()
                }
              }

              modePillButton(
                icon: repeatIcon,
                isActive: playerState.repeatMode != .off,
                accessibilityLabel: repeatTitle
              ) {
                Haptics.light.vibrate(isHapticsEnabled: themeState.isHapticsEnabled)
                playerState.cycleRepeatMode()
              }

              modePillButton(
                icon: "infinity",
                isActive: playerState.isAutoplayEnabled,
                accessibilityLabel: playerState.isAutoplayEnabled ? "Nonstop Playback On" : "Nonstop Playback Off"
              ) {
                Haptics.light.vibrate(isHapticsEnabled: themeState.isHapticsEnabled)
                playerState.toggleAutoplay()
              }
            }
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
          }
        }

        if !playerState.userQueue.isEmpty {
          Section {
            ForEach(Array(playerState.userQueue.enumerated()), id: \.offset) { idx, item in
              queueRow(item: item) {
                playerState.play(playerIndex: PlayerIndex(queueType: .user, index: idx))
              }
            }
            .onMove { from, to in
              guard let source = from.first else { return }
              let dest = to > source ? to - 1 : to
              guard source != dest else { return }
              playerState.movePlayable(
                from: PlayerIndex(queueType: .user, index: source),
                to: PlayerIndex(queueType: .user, index: dest)
              )
            }
            .onDelete { offsets in
              for idx in offsets.sorted(by: >) {
                playerState.removePlayable(at: PlayerIndex(queueType: .user, index: idx))
              }
            }
          } header: {
            HStack {
              Text("Playing Next")
                .foregroundStyle(.secondary)
              Spacer()
              Button("Clear") {
                playerState.clearUserQueue()
              }
              .font(.caption.weight(.semibold))
            }
          }
        }

        Section {
          if playerState.nextQueue.isEmpty {
            Text("End of Queue")
              .font(.subheadline)
              .foregroundStyle(.secondary)
              .listRowBackground(Color.clear)
          } else {
            ForEach(Array(playerState.nextQueue.enumerated()), id: \.offset) { idx, item in
              queueRow(item: item) {
                playerState.play(playerIndex: PlayerIndex(queueType: .next, index: idx))
              }
            }
            .onMove { from, to in
              guard let source = from.first else { return }
              let dest = to > source ? to - 1 : to
              guard source != dest else { return }
              playerState.movePlayable(
                from: PlayerIndex(queueType: .next, index: source),
                to: PlayerIndex(queueType: .next, index: dest)
              )
            }
            .onDelete { offsets in
              for idx in offsets.sorted(by: >) {
                playerState.removePlayable(at: PlayerIndex(queueType: .next, index: idx))
              }
            }
          }
        } header: {
          HStack {
            Text(playerState.contextName.isEmpty ? "Continue Playing" : "From \(playerState.contextName)")
              .foregroundStyle(.secondary)
            Spacer()
            if !playerState.nextQueue.isEmpty {
              Button("Clear") {
                playerState.clearContextQueue()
              }
              .font(.caption.weight(.semibold))
            }
          }
        }
      }
      .listStyle(.plain)
      .scrollContentBackground(.hidden)
      .environment(\.editMode, $editMode)
      .onAppear {
        guard !didScrollToCurrent, !playerState.prevQueue.isEmpty else { return }
        didScrollToCurrent = true
        DispatchQueue.main.async {
          proxy.scrollTo("nowPlayingSection", anchor: .top)
        }
      }
    }
  }

  private func modePillButton(
    icon: String,
    isActive: Bool,
    accessibilityLabel: String,
    action: @escaping () -> ()
  ) -> some View {
    Button(action: action) {
      Image(systemName: icon)
        .font(.system(size: 18, weight: .semibold))
        .foregroundStyle(isActive ? Color.white : Color.primary.opacity(0.75))
        .frame(maxWidth: .infinity)
        .frame(height: 40)
        .background(
          isActive ? Color.white.opacity(0.28) : Color.primary.opacity(0.12),
          in: RoundedRectangle(cornerRadius: 12, style: .continuous)
        )
        .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
    .buttonStyle(.plain)
    .accessibilityLabel(accessibilityLabel)
  }

  private var repeatTitle: String {
    switch playerState.repeatMode {
    case .off: "Repeat"
    case .all: "Repeat All"
    case .single: "Repeat 1"
    }
  }

  private var repeatIcon: String {
    switch playerState.repeatMode {
    case .off, .all: "repeat"
    case .single: "repeat.1"
    }
  }

  private func queueRow(item: AbstractPlayable, onTap: @escaping () -> ()) -> some View {
    HStack(spacing: 12) {
      EntityArtworkView(entity: item, cornerRadius: 6)
        .frame(width: 42, height: 42)
      VStack(alignment: .leading, spacing: 2) {
        Text(item.title)
          .font(.subheadline.weight(.medium))
          .lineLimit(1)
        Text(item.creatorName)
          .font(.caption)
          .foregroundStyle(.secondary)
          .lineLimit(1)
      }
      Spacer()
      if item.duration > 0 {
        Text(item.duration.asColonDurationString)
          .font(.caption.monospacedDigit())
          .foregroundStyle(.secondary)
      }
    }
    .contentShape(Rectangle())
    .listRowBackground(Color.clear)
    .onTapGesture(perform: onTap)
    .entityContextMenu(for: item)
  }
}
