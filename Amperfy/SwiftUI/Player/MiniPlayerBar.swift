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

  var body: some View {
    #if targetEnvironment(macCatalyst)
      macDesktopBody
    #else
      iosBody
    #endif
  }

  #if targetEnvironment(macCatalyst)
    private var macDesktopBody: some View {
      VStack(spacing: 0) {
        HStack(spacing: 14) {
          // Track info (click to expand Now Playing)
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
            .frame(width: 42, height: 42)

            VStack(alignment: .leading, spacing: 2) {
              Text(playerState.displayTitle)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.primary)
                .lineLimit(1)
              if !playerState.displaySubtitle.isEmpty {
                Text(playerState.displaySubtitle)
                  .font(.caption)
                  .foregroundStyle(.secondary)
                  .lineLimit(1)
              }
            }
          }
          .frame(minWidth: 160, maxWidth: 280, alignment: .leading)
          .contentShape(Rectangle())
          .onTapGesture {
            coordinator.presentNowPlaying(.open)
          }

          Spacer(minLength: 8)

          // Center transport controls
          HStack(spacing: 14) {
            Button {
              playerState.playPreviousOrReplay()
            } label: {
              Image(systemName: playerState.playerMode == .music ? "backward.fill" : "gobackward.15")
                .font(.system(size: 16, weight: .semibold))
                .frame(width: 30, height: 30)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(playerState.playerMode == .music ? "Previous" : "Skip Back")

            Button {
              playerState.togglePlayPause()
            } label: {
              Image(systemName: playButtonIcon)
                .font(.system(size: 22, weight: .semibold))
                .contentTransition(.identity)
                .transaction { $0.animation = nil }
                .frame(width: 34, height: 34)
                .contentShape(Rectangle())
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
                .font(.system(size: 16, weight: .semibold))
                .frame(width: 30, height: 30)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(playerState.playerMode == .music ? "Next" : "Skip Forward")
          }

          Spacer(minLength: 8)

          // Right desktop controls: Like, Volume, Pop-out Mini Player, Expand
          HStack(spacing: 10) {
            if playerState.isFavoritable, !themeState.isOfflineMode {
              Button {
                Task { await playerState.toggleCurrentFavorite() }
              } label: {
                Image(systemName: playerState.isFavorite ? "heart.fill" : "heart")
                  .font(.system(size: 15, weight: .semibold))
                  .foregroundStyle(playerState.isFavorite ? Color.primary : Color.secondary)
                  .frame(width: 28, height: 28)
                  .contentShape(Rectangle())
              }
              .buttonStyle(.plain)
              .accessibilityLabel(playerState.isFavorite ? "Unfavorite" : "Favorite")
            }

            PlayerVolumeBar(compact: true)

            Button {
              if appDelegate.isShowingMiniPlayer {
                appDelegate.closeMiniPlayer()
              } else {
                appDelegate.showMiniPlayer()
              }
            } label: {
              Image(systemName: "pip.enter")
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: 28, height: 28)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Open Floating Mini Player")
            .accessibilityLabel("Mini Player Window")

            Button {
              coordinator.presentNowPlaying(.open)
            } label: {
              Image(systemName: "chevron.up")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.secondary)
                .frame(width: 28, height: 28)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Show Now Playing")
            .accessibilityLabel("Expand Now Playing")
          }
        }
        .padding(.horizontal, 16)
        .frame(maxHeight: .infinity)

        if playerState.currentlyPlaying != nil, !playerState.isLiveRadio, !coordinator.isNowPlayingPresented {
          MiniPlayerProgressStrip(accentColor: themeState.accentColor)
        }
      }
    }
  #endif

  private var iosBody: some View {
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

      if !isInline, playerState.currentlyPlaying != nil, !playerState.isLiveRadio, !coordinator.isNowPlayingPresented {
        MiniPlayerProgressStrip(accentColor: themeState.accentColor)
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

/// Isolated progress strip so `MiniPlayerBar` (the zoom transition source) does not
/// re-evaluate its entire body on every `elapsedTime` timer tick.
private struct MiniPlayerProgressStrip: View {
  let accentColor: Color
  @Environment(PlayerState.self)
  private var playerState

  private var progress: Double {
    guard playerState.duration > 0, !playerState.isLiveRadio else { return 0 }
    return min(max(playerState.elapsedTime / playerState.duration, 0), 1)
  }

  var body: some View {
    GeometryReader { geo in
      Rectangle()
        .fill(accentColor.opacity(0.75))
        .frame(width: geo.size.width * progress, height: 2)
    }
    .frame(height: 2)
  }
}
