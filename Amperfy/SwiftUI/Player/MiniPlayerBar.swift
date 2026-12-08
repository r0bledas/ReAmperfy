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
              MarqueeText(text: playerState.displayTitle, font: .subheadline.weight(.semibold), height: 20)
                .foregroundStyle(.primary)
              if !playerState.displaySubtitle.isEmpty {
                MarqueeText(text: playerState.displaySubtitle, font: .caption, height: 16)
                  .foregroundStyle(.secondary)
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
          MarqueeText(
            text: playerState.displayTitle,
            font: .subheadline.weight(.semibold),
            height: 20
          )
          .foregroundStyle(.primary)

          if !isInline, !playerState.displaySubtitle.isEmpty {
            MarqueeText(
              text: playerState.displaySubtitle,
              font: .caption,
              height: 16
            )
            .foregroundStyle(.secondary)
          }
        }
        .frame(maxWidth: .infinity, alignment: .leading)

        Button {
          AppHaptics.tap()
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
            AppHaptics.tap()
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
  @Environment(AppThemeState.self)
  private var themeState
  @State
  private var albumAccentColor: Color?

  private var progress: Double {
    guard playerState.duration > 0, !playerState.isLiveRadio else { return 0 }
    return min(max(playerState.elapsedTime / playerState.duration, 0), 1)
  }

  private var currentArtworkPath: String? {
    guard let playable = playerState.currentlyPlaying else { return nil }
    let accounts = AmperKit.shared.storage.settings.accounts
    let pref: ArtworkDisplayPreference
    if let accountInfo = playable.account?.info {
      pref = accounts.getSetting(accountInfo).read.artworkDisplayPreference
    } else {
      pref = accounts.activeSetting.read.artworkDisplayPreference
    }
    return playable.imagePath(setting: pref) ?? playable.asSong?.album?.imagePath(setting: pref)
  }

  private var barColor: Color {
    switch themeState.miniPlayerProgressColorMode {
    case .albumColor:
      if let path = currentArtworkPath,
         let cached = ArtworkImageCache.shared.cachedPalette(for: path) {
        return cached.highlight
      }
      return albumAccentColor ?? accentColor
    case .accent:
      return accentColor
    case .white:
      return .white
    case .custom:
      return themeState.miniPlayerProgressCustomColor
    }
  }

  var body: some View {
    GeometryReader { geo in
      let width = max(geo.size.width, 1)
      ZStack(alignment: .leading) {
        Capsule()
          .fill(Color.primary.opacity(0.14))
        Capsule()
          .fill(barColor)
          .frame(width: max(width * progress, progress > 0 ? 4 : 0))
          .animation(.linear(duration: 0.25), value: progress)
      }
    }
    .frame(height: 4)
    .padding(.horizontal, 12)
    .animation(.easeInOut(duration: 0.45), value: barColor)
    .task(id: "\(currentArtworkPath ?? "")|\(playerState.artworkRevision)|\(themeState.miniPlayerProgressColorMode.rawValue)") {
      guard themeState.miniPlayerProgressColorMode == .albumColor,
            let path = currentArtworkPath
      else {
        albumAccentColor = nil
        return
      }
      if let cached = ArtworkImageCache.shared.cachedPalette(for: path) {
        albumAccentColor = cached.highlight
      } else if let extracted = await ArtworkImageCache.shared.palette(for: path) {
        albumAccentColor = extracted.highlight
      }
    }
  }
}
