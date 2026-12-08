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
        // Canonical History above the active queue (oldest at top -> most recent right above)
        if !playerState.prevQueue.isEmpty {
          Section {
            queueSectionDivider(title: "Previously Played")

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
          }
        }

        // Clean icon-only Shuffle / Repeat / Autoplay pill bar (anchor point on open)
        if playerState.playerMode == .music {
          Section {
            if !playerState.userQueue.isEmpty || !playerState.nextQueue.isEmpty {
              queueSectionDivider(
                title: "Queue",
                actionTitle: editMode == .active ? "Done" : "Reorder"
              ) {
                withAnimation {
                  editMode = editMode == .active ? .inactive : .active
                }
              }
            }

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
            .id("queueAnchor")
          }
        }

        if !playerState.userQueue.isEmpty {
          Section {
            queueSectionDivider(title: "Playing Next", actionTitle: "Clear") {
              playerState.clearUserQueue()
            }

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
          }
        }

        Section {
          queueSectionDivider(
            title: playerState.contextName.isEmpty ? "Continue Playing" : "From \(playerState.contextName)",
            actionTitle: playerState.nextQueue.isEmpty ? nil : "Clear",
            action: playerState.nextQueue.isEmpty ? nil : { playerState.clearContextQueue() }
          )

          if playerState.nextQueue.isEmpty {
            Text("End of Queue")
              .font(.subheadline)
              .foregroundStyle(Color.white.opacity(0.65))
              .listRowBackground(Color.clear)
              .listRowSeparator(.hidden)
              .id(playerState.playerMode == .music ? "endOfQueue" : "queueAnchor")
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
        }
      }
      .listStyle(.plain)
      .scrollContentBackground(.hidden)
      .mask {
        VStack(spacing: 0) {
          LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom)
            .frame(height: 16)
          Color.black
          LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom)
            .frame(height: 20)
        }
      }
      .environment(\.editMode, $editMode)
      .onAppear {
        guard !didScrollToCurrent, !playerState.prevQueue.isEmpty else { return }
        didScrollToCurrent = true
        DispatchQueue.main.async {
          proxy.scrollTo("queueAnchor", anchor: .top)
        }
      }
    }
  }

  private func queueSectionDivider(
    title: String,
    actionTitle: String? = nil,
    action: (() -> ())? = nil
  ) -> some View {
    VStack(alignment: .leading, spacing: 6) {
      LinearGradient(
        colors: [.clear, Color.white.opacity(0.22), Color.white.opacity(0.22), .clear],
        startPoint: .leading,
        endPoint: .trailing
      )
      .frame(height: 0.5)

      HStack(alignment: .firstTextBaseline) {
        Text(title)
          .font(.subheadline.weight(.bold))
          .foregroundStyle(Color.white.opacity(0.95))
          .lineLimit(1)
        Spacer(minLength: 8)
        if let actionTitle, let action {
          Button(actionTitle, action: action)
            .font(.caption.weight(.semibold))
            .foregroundStyle(Color.white.opacity(0.85))
            .buttonStyle(.plain)
        }
      }
    }
    .padding(.top, 8)
    .padding(.bottom, 2)
    .listRowBackground(Color.clear)
    .listRowSeparator(.hidden)
    .moveDisabled(true)
    .deleteDisabled(true)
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
