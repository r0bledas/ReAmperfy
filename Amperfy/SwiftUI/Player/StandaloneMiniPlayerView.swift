//
//  StandaloneMiniPlayerView.swift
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

/// Standalone player view hosted in `MiniPlayerSceneDelegate` for multi-window iPadOS / macOS.
struct StandaloneMiniPlayerView: View {
  @State
  private var playerState = PlayerState(player: AmperKit.shared.player)
  @State
  private var themeState: AppThemeState = {
    if let shared = AppThemeState.shared {
      return shared
    }
    let state = AppThemeState()
    state.refreshFromStorage()
    return state
  }()

  var body: some View {
    VStack(spacing: 16) {
      HStack(spacing: 14) {
        Group {
          if let playable = playerState.currentlyPlaying {
            EntityArtworkView(entity: playable, cornerRadius: 10)
          } else {
            EntityArtworkView(
              artworkType: playerState.playerMode == .music ? .song : .podcastEpisode,
              cornerRadius: 10
            )
          }
        }
        .frame(width: 72, height: 72)

        VStack(alignment: .leading, spacing: 4) {
          Text(playerState.displayTitle)
            .font(.headline)
            .lineLimit(1)
          Text(playerState.displaySubtitle)
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .lineLimit(1)
        }
        Spacer()
      }

      PlayerScrubberView()

      HStack(spacing: 32) {
        Button {
          if playerState.playerMode == .music {
            playerState.playPreviousOrReplay()
          } else {
            playerState.skipBackward()
          }
        } label: {
          Image(systemName: playerState.playerMode == .music ? "backward.fill" : "gobackward.15")
            .font(.title2)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(playerState.playerMode == .music ? "Previous" : "Skip Back 15 Seconds")

        Button {
          playerState.togglePlayPause()
        } label: {
          Image(systemName: playPauseIcon)
            .font(.system(size: 40))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(playerState.isPlaying ? "Pause" : "Play")

        Button {
          if playerState.playerMode == .music {
            playerState.playNext()
          } else {
            playerState.skipForward()
          }
        } label: {
          Image(systemName: playerState.playerMode == .music ? "forward.fill" : "goforward.30")
            .font(.title2)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(playerState.playerMode == .music ? "Next" : "Skip Forward 30 Seconds")
      }

      HStack(spacing: 10) {
        Image(systemName: "speaker.fill")
          .font(.caption)
          .foregroundStyle(.secondary)
        Slider(
          value: Binding(
            get: { playerState.volume },
            set: { playerState.setVolume($0) }
          ),
          in: 0 ... 1
        )
        .accessibilityLabel("Volume")
        Image(systemName: "speaker.wave.3.fill")
          .font(.caption)
          .foregroundStyle(.secondary)
      }
    }
    .padding(20)
    .environment(playerState)
    .environment(themeState)
    .tint(themeState.accentColor)
  }

  private var playPauseIcon: String {
    if playerState.isPlaying {
      return playerState.player.isStopInsteadOfPause ? "stop.circle.fill" : "pause.circle.fill"
    }
    return "play.circle.fill"
  }
}
