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
  private var didScrollToCurrent = false

  private var mainQueueTitle: String {
    if !playerState.userQueue.isEmpty {
      return "Continue Playing"
    }
    return "Queue"
  }

  var body: some View {
    VStack(spacing: 10) {
      // Fixed Shuffle / Repeat / Nonstop pill bar directly below compact Now Playing header
      if playerState.playerMode == .music {
        HStack(spacing: 10) {
          if themeState.isPlayerShuffleButtonEnabled {
            shufflePillButton
          }

          modePillButton(
            icon: repeatIcon,
            isActive: playerState.repeatMode != .off,
            accessibilityLabel: repeatTitle
          ) {
            AppHaptics.tap()
            playerState.cycleRepeatMode()
          }

          modePillButton(
            icon: "infinity",
            isActive: playerState.isAutoplayEnabled,
            accessibilityLabel: playerState.isAutoplayEnabled ? "Nonstop Playback On" : "Nonstop Playback Off"
          ) {
            AppHaptics.tap()
            playerState.toggleAutoplay()
          }
        }
      }

      ScrollViewReader { proxy in
        List {
          // Canonical History above the active queue (oldest at top -> most recent right above)
          if !playerState.prevQueue.isEmpty {
            Section {
              queueSectionHeader(title: "History")

              ForEach(Array(playerState.prevQueue.enumerated()), id: \.offset) { idx, item in
                queueRow(item: item, isMovable: false) {
                  AppHaptics.tap()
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

          if !playerState.userQueue.isEmpty {
            Section {
              queueSectionHeader(title: "Playing Next")
                .id("queueAnchor")

              ForEach(Array(playerState.userQueue.enumerated()), id: \.offset) { idx, item in
                queueRow(item: item, isMovable: true) {
                  AppHaptics.tap()
                  playerState.play(
                    playerIndex: PlayerIndex(queueType: .user, index: idx),
                    initiation: .userQueued
                  )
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
            queueSectionHeader(title: mainQueueTitle)
              .id(playerState.userQueue.isEmpty ? "queueAnchor" : "mainQueueHeader")

            if playerState.nextQueue.isEmpty {
              Text("No Upcoming Songs")
                .font(.subheadline)
                .foregroundStyle(Color.white.opacity(0.55))
                .padding(.vertical, 8)
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            } else {
              ForEach(Array(playerState.nextQueue.enumerated()), id: \.offset) { idx, item in
                queueRow(item: item, isMovable: true) {
                  AppHaptics.tap()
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
        .listRowSpacing(2)
        .scrollContentBackground(.hidden)
        .mask {
          VStack(spacing: 0) {
            LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom)
              .frame(height: 14)
            Color.black
            LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom)
              .frame(height: 18)
          }
        }
        .onAppear {
          guard !didScrollToCurrent, !playerState.prevQueue.isEmpty else { return }
          didScrollToCurrent = true
          DispatchQueue.main.async {
            proxy.scrollTo("queueAnchor", anchor: .top)
          }
        }
      }
    }
  }

  private func queueSectionHeader(title: String) -> some View {
    Text(title)
      .font(.headline.weight(.bold))
      .foregroundStyle(Color.white.opacity(0.95))
      .lineLimit(1)
      .padding(.top, 10)
      .padding(.bottom, 2)
      .listRowInsets(EdgeInsets(top: 4, leading: 4, bottom: 4, trailing: 4))
      .listRowBackground(Color.clear)
      .listRowSeparator(.hidden)
      .moveDisabled(true)
      .deleteDisabled(true)
  }

  private var shuffleAccessibilityLabel: String {
    if playerState.isShuffle && playerState.isSmartShuffleActive {
      return "Smart Shuffle On"
    }
    return playerState.isShuffle ? "Shuffle On" : "Shuffle Off"
  }

  private var shufflePillButton: some View {
    let isSmart = playerState.isShuffle && playerState.isSmartShuffleActive
    let isLegacy = playerState.isShuffle && !playerState.isSmartShuffleActive
    return Button {
      AppHaptics.tap()
      playerState.toggleShuffle()
    } label: {
      HStack(spacing: 4) {
        Image(systemName: "shuffle")
          .font(.system(size: 18, weight: .semibold))
        if isSmart {
          Image(systemName: "sparkles")
            .font(.system(size: 12, weight: .bold))
        }
      }
      .foregroundStyle((isSmart || isLegacy) ? Color.white : Color.white.opacity(0.72))
      .frame(maxWidth: .infinity)
      .frame(height: 40)
      .background(
        isSmart
          ? themeState.accentColor.opacity(0.52)
          : (isLegacy ? Color.white.opacity(0.28) : Color.white.opacity(0.10)),
        in: RoundedRectangle(cornerRadius: 12, style: .continuous)
      )
      .overlay {
        if isSmart {
          RoundedRectangle(cornerRadius: 12, style: .continuous)
            .strokeBorder(Color.white.opacity(0.28), lineWidth: 1)
        }
      }
      .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
    .buttonStyle(.plain)
    .accessibilityLabel(shuffleAccessibilityLabel)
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
        .foregroundStyle(isActive ? Color.white : Color.white.opacity(0.72))
        .frame(maxWidth: .infinity)
        .frame(height: 40)
        .background(
          isActive ? Color.white.opacity(0.28) : Color.white.opacity(0.10),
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

  private func queueRow(
    item: AbstractPlayable,
    isMovable: Bool,
    onTap: @escaping () -> ()
  ) -> some View {
    HStack(spacing: 12) {
      EntityArtworkView(entity: item, cornerRadius: 8)
        .frame(width: 44, height: 44)

      VStack(alignment: .leading, spacing: 2) {
        Text(item.title)
          .font(.subheadline.weight(.medium))
          .foregroundStyle(Color.white.opacity(0.96))
          .lineLimit(1)
        Text(item.creatorName)
          .font(.caption)
          .foregroundStyle(Color.white.opacity(0.62))
          .lineLimit(1)
      }

      Spacer(minLength: 8)

      if isMovable {
        Image(systemName: "line.3.horizontal")
          .font(.system(size: 14, weight: .semibold))
          .foregroundStyle(Color.white.opacity(0.38))
      } else if item.duration > 0 {
        Text(item.duration.asColonDurationString)
          .font(.caption.monospacedDigit())
          .foregroundStyle(Color.white.opacity(0.55))
      }
    }
    .padding(.vertical, 6)
    .padding(.horizontal, 8)
    .contentShape(Rectangle())
    .contentShape(.dragPreview, RoundedRectangle(cornerRadius: 12, style: .continuous))
    .listRowInsets(EdgeInsets(top: 1, leading: 0, bottom: 1, trailing: 0))
    .listRowBackground(Color.clear)
    .listRowSeparator(.hidden)
    .onTapGesture(perform: onTap)
  }
}
