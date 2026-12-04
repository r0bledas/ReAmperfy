//
//  MiniPlayerBar.swift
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

struct MiniPlayerBar: View {
  @Environment(AppCoordinator.self)
  private var coordinator
  @Environment(PlayerState.self)
  private var playerState
  @Environment(AppThemeState.self)
  private var themeState
  #if !targetEnvironment(macCatalyst)
    @Environment(\.tabViewBottomAccessoryPlacement)
    private var placement

    private var isInline: Bool {
      placement == .inline
    }
  #else
    private var isInline: Bool { false }
  #endif

  private var progress: Double {
    guard playerState.duration > 0, !playerState.isLiveRadio else { return 0 }
    return min(max(playerState.elapsedTime / playerState.duration, 0), 1)
  }

  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 10) {
        Group {
          if let playable = playerState.currentlyPlaying {
            EntityArtworkView(entity: playable, cornerRadius: 6)
          } else {
            EntityArtworkView(
              artworkType: playerState.playerMode == .music ? .song : .podcastEpisode,
              cornerRadius: 6
            )
          }
        }
        .frame(width: isInline ? 30 : 36, height: isInline ? 30 : 36)

        VStack(alignment: .leading, spacing: 1) {
          Text(playerState.displayTitle)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.primary)
            .lineLimit(1)

          if !isInline, !playerState.displaySubtitle.isEmpty {
            Text(playerState.displaySubtitle)
              .font(.caption)
              .foregroundStyle(.secondary)
              .lineLimit(1)
          }
        }

        Spacer(minLength: 8)

        Button {
          Haptics.light.vibrate(isHapticsEnabled: themeState.isHapticsEnabled)
          playerState.togglePlayPause()
        } label: {
          Image(systemName: playButtonIcon)
            .font(.system(size: isInline ? 17 : 19, weight: .semibold))
            .contentTransition(.identity)
            .transaction { $0.animation = nil }
            .frame(width: 32, height: 32)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(playerState.isPlaying ? "Pause" : "Play")

        if !isInline {
          Button {
            Haptics.light.vibrate(isHapticsEnabled: themeState.isHapticsEnabled)
            if playerState.playerMode == .music {
              playerState.playNext()
            } else {
              playerState.skipForward()
            }
          } label: {
            Image(systemName: playerState.playerMode == .music ? "forward.fill" : "goforward.30")
              .font(.system(size: 16, weight: .semibold))
              .frame(width: 32, height: 32)
              .contentShape(Rectangle())
          }
          .buttonStyle(.plain)
          .accessibilityLabel(playerState.playerMode == .music ? "Next" : "Skip Forward")
        }
      }
      .padding(.horizontal, 12)
      .frame(maxHeight: .infinity)
      .contentShape(Rectangle())
      .onTapGesture {
        coordinator.presentNowPlaying(.open)
      }

      if !isInline, playerState.currentlyPlaying != nil, !playerState.isLiveRadio {
        GeometryReader { geo in
          Rectangle()
            .fill(themeState.accentColor.opacity(0.7))
            .frame(width: geo.size.width * progress, height: 2)
        }
        .frame(height: 2)
      }
    }
  }

  private var playButtonIcon: String {
    if playerState.isPlaying {
      return playerState.player.isStopInsteadOfPause ? "stop.fill" : "pause.fill"
    }
    return "play.fill"
  }
}
