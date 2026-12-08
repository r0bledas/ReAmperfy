//
//  NowPlayingView.swift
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
import UIKit

struct NowPlayingView: View {
  let account: Account

  enum CenterMode {
    case artwork
    case lyrics
    case queue
    case visualizer
  }

  @Environment(AppCoordinator.self)
  private var coordinator
  @Environment(PlayerState.self)
  private var playerState
  @Environment(AppThemeState.self)
  private var themeState
  @Environment(\.dismiss)
  private var dismiss
  @Environment(\.accessibilityReduceTransparency)
  private var reduceTransparency
  @Environment(\.colorScheme)
  private var systemColorScheme

  @State
  private var centerMode: CenterMode = .artwork
  @State
  private var palette: ArtworkPalette = .fallback
  @Namespace
  private var artworkMorphNamespace

  private var isSleepTimerActive: Bool {
    _ = themeState.entityMutationRevision
    _ = playerState.isPlaying
    return appDelegate.sleepTimer != nil || playerState.player.isShouldPauseAfterFinishedPlaying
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
    if let direct = playable.imagePath(setting: pref) {
      return direct
    }
    return playable.asSong?.album?.imagePath(setting: pref)
  }

  var body: some View {
    VStack(spacing: 14) {
      Capsule()
        .fill(Color.primary.opacity(0.28))
        .frame(width: 38, height: 5)
        .padding(.top, 6)

      headerBar

      if centerMode == .queue || centerMode == .lyrics {
        compactNowPlayingHeader
      }

      // Center Stage
      Group {
        switch centerMode {
        case .artwork:
          artworkStage
        case .lyrics:
          LyricsPlayerView(song: playerState.currentlyPlaying?.asSong, seekOnTap: true)
        case .queue:
          QueuePlayerView()
        case .visualizer:
          VisualizerPlayerView()
        }
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)

      if centerMode == .artwork || centerMode == .visualizer {
        trackInfoRow
      }

      PlayerScrubberView(
        qualityText: playerState.audioQualitySummary(detailed: themeState.isShowFullAudioQualityDetails),
        onQualityTap: {
          if let playable = playerState.currentlyPlaying {
            coordinator.openInfo(for: playable)
          }
        }
      )

      transportControls

      #if targetEnvironment(macCatalyst)
        PlayerVolumeBar()
          .padding(.horizontal, 8)
      #endif

      bottomUtilityBar
    }
    .padding(.horizontal, 24)
    .padding(.bottom, 16)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background {
      ambientBackground
    }
    .environment(\.colorScheme, reduceTransparency ? systemColorScheme : .dark)
    .preferredColorScheme(reduceTransparency ? nil : .dark)
    .presentationDragIndicator(.hidden)
    .presentationCornerRadius(28)
    .task(id: "\(currentArtworkPath ?? "")|\(playerState.artworkRevision)") {
      await updatePalette()
    }
    .sheet(
      isPresented: Binding(
        get: { coordinator.playlistPickerSongs != nil },
        set: { if !$0 { coordinator.playlistPickerSongs = nil } }
      )
    ) {
      if let songs = coordinator.playlistPickerSongs {
        PlaylistPickerSheet(account: account, songsToAdd: songs)
      }
    }
    .sheet(
      isPresented: Binding(
        get: { coordinator.lyricsSheetSong != nil },
        set: { if !$0 { coordinator.lyricsSheetSong = nil } }
      )
    ) {
      if let song = coordinator.lyricsSheetSong {
        LyricsSheet(song: song)
      }
    }
    .sheet(
      isPresented: Binding(
        get: { coordinator.episodeDetailItem != nil },
        set: { if !$0 { coordinator.episodeDetailItem = nil } }
      )
    ) {
      if let episode = coordinator.episodeDetailItem {
        EpisodeDetailSheet(episode: episode)
      }
    }
    .sheet(
      isPresented: Binding(
        get: { coordinator.infoSheetContainer != nil },
        set: { if !$0 { coordinator.infoSheetContainer = nil } }
      )
    ) {
      if let container = coordinator.infoSheetContainer {
        MediaInfoSheet(container: container)
      }
    }
    .alert(
      "Large Download",
      isPresented: Binding(
        get: { coordinator.pendingLargeDownload != nil },
        set: { if !$0 { coordinator.pendingLargeDownload = nil } }
      )
    ) {
      Button("Download") {
        if let container = coordinator.pendingLargeDownload {
          EntityActionCoordinator.download(container: container, confirmedLargeDownload: true)
        }
        coordinator.pendingLargeDownload = nil
      }
      Button("Cancel", role: .cancel) {
        coordinator.pendingLargeDownload = nil
      }
    } message: {
      if let container = coordinator.pendingLargeDownload {
        let count = container.playables.filter { !$0.isCached }.count
        Text("This will download \(count) items to your device. Continue?")
      }
    }
    .onAppear {
      appDelegate.userStatistics.visited(.popupPlayer)
    }
    .onChange(of: playerState.playerMode) { _, newMode in
      if newMode != .music, centerMode == .lyrics {
        withAnimation(.easeInOut(duration: 0.2)) {
          centerMode = .artwork
        }
      }
    }
    .onChange(of: playerState.isLiveRadio) { _, isRadio in
      if isRadio, centerMode == .lyrics {
        withAnimation(.easeInOut(duration: 0.2)) {
          centerMode = .artwork
        }
      }
    }
  }

  // MARK: - Ambient Background

  private var activePalette: ArtworkPalette {
    if let path = currentArtworkPath, let cached = ArtworkImageCache.shared.cachedPalette(for: path) {
      return cached
    }
    return palette
  }

  @ViewBuilder
  private var ambientBackground: some View {
    if reduceTransparency {
      Color(.systemBackground).ignoresSafeArea()
    } else {
      let current = activePalette
      ZStack {
        LinearGradient(
          colors: [
            current.deep,
            current.primary.opacity(0.85),
            current.secondary.opacity(0.90),
            Color.black.opacity(0.94),
          ],
          startPoint: .topLeading,
          endPoint: .bottomTrailing
        )

        RadialGradient(
          colors: [current.highlight.opacity(0.65), Color.clear],
          center: UnitPoint(x: 0.25, y: 0.22),
          startRadius: 10,
          endRadius: 360
        )

        RadialGradient(
          colors: [current.primary.opacity(0.55), Color.clear],
          center: UnitPoint(x: 0.80, y: 0.48),
          startRadius: 10,
          endRadius: 340
        )

        RadialGradient(
          colors: [current.secondary.opacity(0.45), Color.clear],
          center: UnitPoint(x: 0.30, y: 0.82),
          startRadius: 10,
          endRadius: 320
        )

        LinearGradient(
          colors: [
            Color.black.opacity(0.12),
            Color.black.opacity(0.24),
            Color.black.opacity(0.50),
          ],
          startPoint: .top,
          endPoint: .bottom
        )
      }
      .ignoresSafeArea()
      .animation(.easeInOut(duration: 1.65), value: current)
    }
  }

  @MainActor
  private func updatePalette() async {
    guard let path = currentArtworkPath else {
      palette = .fallback
      return
    }
    if let cached = ArtworkImageCache.shared.cachedPalette(for: path) {
      palette = cached
      return
    }
    if let extracted = await ArtworkImageCache.shared.palette(for: path) {
      palette = extracted
    } else {
      palette = .fallback
    }
  }

  // MARK: - Header Bar

  private var headerContextTitle: String? {
    let trimmed = playerState.contextName.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty,
          trimmed != playerState.displayTitle,
          !trimmed.localizedCaseInsensitiveContains("context")
    else { return nil }
    return trimmed
  }

  private var headerBar: some View {
    HStack(spacing: 12) {
      if themeState.isShowMusicPodcastSwitcher {
        Menu {
          Button {
            playerState.setPlayerMode(.music)
          } label: {
            Label("Music", systemImage: "music.note")
          }
          Button {
            playerState.setPlayerMode(.podcast)
          } label: {
            Label("Podcasts", systemImage: "mic.fill")
          }
        } label: {
          HStack(spacing: 6) {
            Image(systemName: playerState.playerMode == .music ? "music.note" : "mic.fill")
            Text(playerState.playerMode == .music ? "Music" : "Podcast")
          }
          .font(.subheadline.weight(.semibold))
          .foregroundStyle(.primary)
          .padding(.horizontal, 12)
          .padding(.vertical, 8)
          .background(Color.primary.opacity(0.14), in: Capsule())
          .frame(minHeight: 44)
          .contentShape(Rectangle())
        }
      } else {
        Color.clear
          .frame(width: 44, height: 44)
      }

      Spacer(minLength: 4)

      if let contextTitle = headerContextTitle {
        Text(contextTitle)
          .font(.subheadline.weight(.medium))
          .foregroundStyle(.secondary)
          .lineLimit(1)
      }

      Spacer(minLength: 4)

      Button {
        AppHaptics.tap()
        dismiss()
      } label: {
        Image(systemName: "chevron.down")
          .font(.system(size: 20, weight: .bold))
          .foregroundStyle(Color.white)
          .frame(width: 34, height: 34)
      }
      .buttonStyle(.glass)
      .buttonBorderShape(.circle)
      .keyboardShortcut(.cancelAction)
      .accessibilityLabel("Close Player")
    }
  }

  // MARK: - Compact Header (Queue / Lyrics Morph Target)

  private var subtitleDisplayString: String {
    if let song = playerState.currentlyPlaying?.asSong {
      if let artistName = song.artist?.name, !artistName.isEmpty {
        return artistName
      }
      return playerState.displaySubtitle
    }
    if let episode = playerState.currentlyPlaying?.asPodcastEpisode,
       let podcastTitle = episode.podcast?.title, !podcastTitle.isEmpty {
      return podcastTitle
    }
    return playerState.displaySubtitle
  }

  private var compactNowPlayingHeader: some View {
    HStack(spacing: 12) {
      Group {
        if let playable = playerState.currentlyPlaying {
          EntityArtworkView(entity: playable, cornerRadius: 8)
        } else {
          EntityArtworkView(
            artworkType: playerState.playerMode == .music ? .song : .podcastEpisode,
            cornerRadius: 8
          )
        }
      }
      .matchedGeometryEffect(id: "heroArtwork", in: artworkMorphNamespace)
      .transition(.identity)
      .frame(width: 50, height: 50)
      .onTapGesture {
        withAnimation(.spring(response: 0.42, dampingFraction: 0.84)) {
          centerMode = .artwork
        }
      }

      VStack(alignment: .leading, spacing: 2) {
        MarqueeText(text: playerState.displayTitle, font: .subheadline.weight(.semibold), height: 22)
          .foregroundStyle(.primary)

        if !subtitleDisplayString.isEmpty {
          MarqueeText(text: subtitleDisplayString, font: .caption, height: 18)
            .foregroundStyle(.secondary)
        }
      }
      .matchedGeometryEffect(id: "heroText", in: artworkMorphNamespace, properties: .position)
      .transition(.identity)
      .onTapGesture {
        withAnimation(.spring(response: 0.42, dampingFraction: 0.84)) {
          centerMode = .artwork
        }
      }

      Spacer(minLength: 4)

      if playerState.isFavoritable, !themeState.isOfflineMode {
        Button {
          Task { await playerState.toggleCurrentFavorite() }
        } label: {
          Image(systemName: playerState.isFavorite ? "heart.fill" : "heart")
            .font(.system(size: 20, weight: .semibold))
            .foregroundStyle(playerState.isFavorite ? Color.white : Color.white.opacity(0.65))
            .contentTransition(.identity)
            .frame(width: 38, height: 38)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(playerState.isFavorite ? "Unfavorite" : "Favorite")
      }

      if let playable = playerState.currentlyPlaying {
        Menu {
          EntityMenuContent(container: playable)
          if themeState.isShowAudioVisualizer {
            Divider()
            Button {
              withAnimation(.spring(response: 0.42, dampingFraction: 0.84)) {
                centerMode = centerMode == .visualizer ? .artwork : .visualizer
              }
            } label: {
              Label(
                centerMode == .visualizer ? "Show Artwork" : "Audio Visualizer",
                systemImage: "waveform"
              )
            }
          }
        } label: {
          Image(systemName: "ellipsis")
            .font(.system(size: 22, weight: .bold))
            .foregroundStyle(Color.white)
            .frame(width: 40, height: 40)
            .contentShape(Rectangle())
        }
      }
    }
    .padding(.vertical, 2)
  }

  // MARK: - Artwork Stage

  private var artworkStage: some View {
    VStack(spacing: 14) {
      Spacer(minLength: 4)

      Group {
        if let playable = playerState.currentlyPlaying {
          EntityArtworkView(entity: playable, cornerRadius: 18)
        } else {
          EntityArtworkView(
            artworkType: playerState.playerMode == .music ? .song : .podcastEpisode,
            cornerRadius: 18
          )
        }
      }
      .matchedGeometryEffect(id: "heroArtwork", in: artworkMorphNamespace)
      .transition(.identity)
      .aspectRatio(1, contentMode: .fit)
      .frame(maxWidth: 340, maxHeight: 340)
      .scaleEffect(playerState.isPlaying ? 1.0 : 0.90)
      .shadow(
        color: .black.opacity(playerState.isPlaying ? 0.32 : 0.18),
        radius: playerState.isPlaying ? 14 : 8,
        y: playerState.isPlaying ? 8 : 4
      )
      .animation(.spring(response: 0.42, dampingFraction: 0.78), value: playerState.isPlaying)

      if themeState.isShowRating, !themeState.isOfflineMode, playerState.isRateable {
        StarRatingPickerView(rating: playerState.currentRating) { newRating in
          Task {
            await playerState.setCurrentRating(newRating)
          }
        }
      }

      Spacer(minLength: 4)
    }
  }

  // MARK: - Track Info Row

  private var trackInfoRow: some View {
    HStack(alignment: .center, spacing: 12) {
      VStack(alignment: .leading, spacing: 3) {
        MarqueeText(text: playerState.displayTitle, font: .title3.bold(), height: 28)
          .foregroundStyle(.primary)

        if let song = playerState.currentlyPlaying?.asSong, !subtitleDisplayString.isEmpty {
          Button {
            if let artist = song.artist {
              coordinator.openInLibrary(.artist(artist.managedObject.objectID))
            } else if let album = song.album {
              coordinator.openInLibrary(
                .album(album.managedObject.objectID, scrollToSongID: song.managedObject.objectID)
              )
            }
          } label: {
            MarqueeText(text: subtitleDisplayString, font: .subheadline, height: 22)
              .foregroundStyle(.secondary)
          }
          .buttonStyle(.plain)
        } else if let episode = playerState.currentlyPlaying?.asPodcastEpisode {
          HStack(spacing: 6) {
            if let podcast = episode.podcast {
              Button {
                coordinator.openInLibrary(
                  .podcast(podcast.managedObject.objectID, scrollToEpisodeID: episode.managedObject.objectID)
                )
              } label: {
                MarqueeText(text: podcast.title, font: .subheadline, height: 22)
                  .foregroundStyle(.secondary)
              }
              .buttonStyle(.plain)
            } else if !playerState.displaySubtitle.isEmpty {
              MarqueeText(text: playerState.displaySubtitle, font: .subheadline, height: 22)
                .foregroundStyle(.secondary)
            }
            Button {
              coordinator.openEpisodeDetail(episode)
            } label: {
              Image(systemName: "info.circle")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Episode Details")
          }
        } else if !playerState.displaySubtitle.isEmpty {
          MarqueeText(text: playerState.displaySubtitle, font: .subheadline, height: 22)
            .foregroundStyle(.secondary)
        }
      }
      .matchedGeometryEffect(id: "heroText", in: artworkMorphNamespace, properties: .position)
      .transition(.identity)

      Spacer(minLength: 8)

      if playerState.isFavoritable, !themeState.isOfflineMode {
        Button {
          Task { await playerState.toggleCurrentFavorite() }
        } label: {
          Image(systemName: playerState.isFavorite ? "heart.fill" : "heart")
            .font(.system(size: 24, weight: .semibold))
            .foregroundStyle(playerState.isFavorite ? Color.white : Color.white.opacity(0.65))
            .contentTransition(.identity)
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(playerState.isFavorite ? "Unfavorite" : "Favorite")
      }

      if let playable = playerState.currentlyPlaying {
        Menu {
          EntityMenuContent(container: playable)
          if themeState.isShowAudioVisualizer {
            Divider()
            Button {
              withAnimation(.spring(response: 0.42, dampingFraction: 0.84)) {
                centerMode = centerMode == .visualizer ? .artwork : .visualizer
              }
            } label: {
              Label(
                centerMode == .visualizer ? "Show Artwork" : "Audio Visualizer",
                systemImage: "waveform"
              )
            }
          }
        } label: {
          Image(systemName: "ellipsis")
            .font(.system(size: 24, weight: .bold))
            .foregroundStyle(Color.white)
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
        }
      }
    }
  }

  // MARK: - Transport Controls

  private var transportControls: some View {
    HStack(spacing: 22) {
      if themeState.isShowMusicPlayerSkipButtons, playerState.playerMode == .music {
        Button {
          Haptics.light.vibrate(isHapticsEnabled: themeState.isHapticsEnabled)
          playerState.skipBackward()
        } label: {
          Image(systemName: "gobackward.10")
            .font(.system(size: 22, weight: .semibold))
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!playerState.player.isSkipAvailable)
      }

      Button {
        Haptics.light.vibrate(isHapticsEnabled: themeState.isHapticsEnabled)
        playerState.playPreviousOrReplay()
      } label: {
        Image(systemName: playerState.playerMode == .music ? "backward.fill" : "gobackward.15")
          .font(.system(size: 30, weight: .semibold))
          .frame(width: 52, height: 52)
          .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .accessibilityLabel(playerState.playerMode == .music ? "Previous" : "Skip Back 15 Seconds")

      Button {
        Haptics.light.vibrate(isHapticsEnabled: themeState.isHapticsEnabled)
        playerState.togglePlayPause()
      } label: {
        Image(systemName: playPauseIcon)
          .font(.system(size: 56, weight: .semibold))
          .contentTransition(.identity)
          .transaction { $0.animation = nil }
          .frame(width: 76, height: 76)
          .contentShape(Circle())
      }
      .buttonStyle(.plain)
      .accessibilityLabel(playerState.isPlaying ? "Pause" : "Play")

      Button {
        Haptics.light.vibrate(isHapticsEnabled: themeState.isHapticsEnabled)
        if playerState.playerMode == .music {
          playerState.playNext()
        } else {
          playerState.skipForward()
        }
      } label: {
        Image(systemName: playerState.playerMode == .music ? "forward.fill" : "goforward.30")
          .font(.system(size: 30, weight: .semibold))
          .frame(width: 52, height: 52)
          .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .accessibilityLabel(playerState.playerMode == .music ? "Next" : "Skip Forward 30 Seconds")

      if themeState.isShowMusicPlayerSkipButtons, playerState.playerMode == .music {
        Button {
          Haptics.light.vibrate(isHapticsEnabled: themeState.isHapticsEnabled)
          playerState.skipForward()
        } label: {
          Image(systemName: "goforward.10")
            .font(.system(size: 22, weight: .semibold))
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!playerState.player.isSkipAvailable)
      }
    }
    .foregroundStyle(.primary)
  }

  private var playPauseIcon: String {
    if playerState.isPlaying {
      return playerState.player.isStopInsteadOfPause ? "stop.circle.fill" : "pause.circle.fill"
    }
    return "play.circle.fill"
  }

  // MARK: - Bottom Utility Bar

  private var bottomUtilityBar: some View {
    HStack {
      if themeState.isShowLyricsButton {
        Button {
          withAnimation(.spring(response: 0.36, dampingFraction: 0.84)) {
            centerMode = centerMode == .lyrics ? .artwork : .lyrics
          }
        } label: {
          Image(systemName: "quote.bubble")
            .font(.system(size: 22, weight: .medium))
            .foregroundStyle(centerMode == .lyrics ? Color.primary : Color.secondary)
            .frame(width: 48, height: 44)
            .background(
              centerMode == .lyrics ? Color.primary.opacity(0.18) : Color.clear,
              in: Circle()
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(playerState.playerMode != .music || playerState.isLiveRadio)
        .accessibilityLabel("Lyrics")

        Spacer()
      }

      if themeState.isShowSpeedControlInPlayer, !playerState.isLiveRadio {
        Menu {
          ForEach(PlaybackRate.allCases, id: \.self) { rate in
            Button {
              playerState.setPlaybackRate(rate)
            } label: {
              if playerState.playbackRate == rate {
                Label(rate.description, systemImage: "checkmark")
              } else {
                Text(rate.description)
              }
            }
          }
        } label: {
          Text(playerState.playbackRate.description)
            .font(.subheadline.weight(.semibold).monospacedDigit())
            .foregroundStyle(playerState.playbackRate != .one ? Color.primary : Color.secondary)
            .frame(minWidth: 44, minHeight: 44)
            .padding(.horizontal, 6)
            .background(
              playerState.playbackRate != .one ? Color.primary.opacity(0.18) : Color.clear,
              in: Capsule()
            )
            .contentShape(Rectangle())
        }
        .accessibilityLabel("Playback Speed")

        Spacer()
      }

      AirPlayRoutePickerView()
        .frame(width: 48, height: 44)

      Spacer()

      Menu {
        if playerState.playerMode == .music {
          if themeState.isPlayerShuffleButtonEnabled {
            Button {
              playerState.toggleShuffle()
            } label: {
              Label(
                playerState.isSmartShuffleActive
                  ? "Smart Shuffle: On"
                  : (playerState.isShuffle ? "Shuffle: On" : "Shuffle: Off"),
                systemImage: playerState.isSmartShuffleActive ? "sparkles" : "shuffle"
              )
            }
          }

          Picker("Repeat", selection: Binding(
            get: { playerState.repeatMode },
            set: { playerState.setRepeatMode($0) }
          )) {
            ForEach(RepeatMode.allCases, id: \.self) { mode in
              Text(mode.description).tag(mode)
            }
          }

          Divider()
        }

        if !playerState.isLiveRadio {
          Picker("Playback Speed", selection: Binding(
            get: { playerState.playbackRate },
            set: { playerState.setPlaybackRate($0) }
          )) {
            ForEach(PlaybackRate.allCases, id: \.self) { rate in
              Text(rate.description).tag(rate)
            }
          }
        }

        if let timer = appDelegate.sleepTimer {
          Button(role: .destructive) {
            appDelegate.sleepTimer?.invalidate()
            appDelegate.sleepTimer = nil
            appDelegate.rebuildMainMenu()
            themeState.notifyEntityMutation()
          } label: {
            Label("Cancel Sleep Timer (\(timer.fireDate.asShortHrMinString))", systemImage: "moon.zzz")
          }
        } else if playerState.player.isShouldPauseAfterFinishedPlaying {
          Button(role: .destructive) {
            playerState.player.isShouldPauseAfterFinishedPlaying = false
            appDelegate.rebuildMainMenu()
            themeState.notifyEntityMutation()
          } label: {
            Label("Cancel End-of-Track Pause", systemImage: "moon.zzz")
          }
        } else {
          Menu {
            Button("End of Current Track") {
              playerState.player.isShouldPauseAfterFinishedPlaying = true
              appDelegate.rebuildMainMenu()
              themeState.notifyEntityMutation()
              NoticeCenter.shared.show(
                title: "Sleep Timer Set",
                subtitle: "Will pause after current track",
                systemImage: "moon.zzz.fill",
                style: .info
              )
            }
            Divider()
            ForEach([5, 10, 15, 30, 45, 60], id: \.self) { minutes in
              Button("\(minutes) Minutes") {
                scheduleSleepTimer(minutes: minutes)
              }
            }
          } label: {
            Label("Sleep Timer", systemImage: "moon.zzz")
          }
        }
      } label: {
        Image(systemName: isSleepTimerActive ? "moon.zzz.fill" : "slider.horizontal.3")
          .font(.system(size: 22, weight: .medium))
          .foregroundStyle(isSleepTimerActive ? Color.primary : Color.secondary)
          .frame(width: 48, height: 44)
          .background(
            isSleepTimerActive ? Color.primary.opacity(0.18) : Color.clear,
            in: Circle()
          )
          .contentShape(Rectangle())
      }

      Spacer()

      Button {
        AppHaptics.tap()
        withAnimation(.spring(response: 0.36, dampingFraction: 0.84)) {
          centerMode = centerMode == .queue ? .artwork : .queue
        }
      } label: {
        Image(systemName: "list.bullet")
          .font(.system(size: 22, weight: .medium))
          .foregroundStyle(centerMode == .queue ? Color.primary : Color.secondary)
          .frame(width: 48, height: 44)
          .background(
            centerMode == .queue ? Color.primary.opacity(0.18) : Color.clear,
            in: Circle()
          )
          .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .accessibilityLabel("Queue")
    }
  }

  private func scheduleSleepTimer(minutes: Int) {
    appDelegate.sleepTimer?.invalidate()
    appDelegate.sleepTimer = Timer.scheduledTimer(
      withTimeInterval: TimeInterval(minutes * 60),
      repeats: false
    ) { _ in
      Task { @MainActor in
        let appDel = UIApplication.shared.delegate as! AppDelegate
        appDel.player.pause()
        appDel.sleepTimer?.invalidate()
        appDel.sleepTimer = nil
        appDel.rebuildMainMenu()
        AppThemeState.shared?.notifyEntityMutation()
        NoticeCenter.shared.show(
          title: "Sleep Timer",
          subtitle: "Paused playback",
          systemImage: "moon.zzz.fill",
          style: .info
        )
      }
    }
    appDelegate.rebuildMainMenu()
    themeState.notifyEntityMutation()
    NoticeCenter.shared.show(
      title: "Sleep Timer Set",
      subtitle: "\(minutes) minutes",
      systemImage: "moon.zzz.fill",
      style: .info
    )
  }
}

// MARK: - MarqueeText

/// Continuous Spotify-style marquee with permanent, smooth dual-sided edge fades when overflowing.
struct MarqueeText: View {
  let text: String
  let font: Font
  var height: CGFloat = 28

  private let gap: CGFloat = 44
  private let fadeWidth: CGFloat = 24

  @State
  private var textWidth: CGFloat = 0
  @State
  private var containerWidth: CGFloat = 0
  @State
  private var offset: CGFloat = 0
  @Environment(\.accessibilityReduceMotion)
  private var reduceMotion

  private var needsScroll: Bool {
    textWidth > containerWidth + 2 && containerWidth > 0 && !reduceMotion
  }

  private var loopDistance: CGFloat {
    textWidth + gap
  }

  var body: some View {
    GeometryReader { geo in
      let width = geo.size.width
      ZStack(alignment: .leading) {
        if needsScroll {
          HStack(spacing: gap) {
            Text(text)
              .font(font)
              .lineLimit(1)
              .fixedSize(horizontal: true, vertical: false)
            Text(text)
              .font(font)
              .lineLimit(1)
              .fixedSize(horizontal: true, vertical: false)
          }
          .padding(.leading, fadeWidth * 0.45)
          .offset(x: offset)
        } else {
          Text(text)
            .font(font)
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
        }
      }
      .frame(width: width, height: height, alignment: .leading)
      .clipped()
      .background(
        Text(text)
          .font(font)
          .lineLimit(1)
          .fixedSize(horizontal: true, vertical: false)
          .hidden()
          .background(
            GeometryReader { textGeo in
              Color.clear
                .onAppear {
                  textWidth = textGeo.size.width
                  containerWidth = width
                }
                .onChange(of: textGeo.size.width) { _, newW in
                  textWidth = newW
                }
            }
          )
      )
      .mask {
        if needsScroll {
          HStack(spacing: 0) {
            LinearGradient(
              colors: [.clear, .black],
              startPoint: .leading,
              endPoint: .trailing
            )
            .frame(width: fadeWidth)

            Color.black

            LinearGradient(
              colors: [.black, .clear],
              startPoint: .leading,
              endPoint: .trailing
            )
            .frame(width: fadeWidth)
          }
        } else {
          Color.black
        }
      }
      .onChange(of: width) { _, newW in
        containerWidth = newW
      }
    }
    .frame(height: height)
    .onChange(of: text) { _, _ in
      var noAnim = Transaction()
      noAnim.disablesAnimations = true
      withTransaction(noAnim) {
        offset = 0
      }
    }
    .task(id: "\(text)|\(Int(textWidth))|\(Int(containerWidth))|\(reduceMotion)") {
      var noAnim = Transaction()
      noAnim.disablesAnimations = true
      withTransaction(noAnim) {
        offset = 0
      }
      guard needsScroll, textWidth > 10, containerWidth > 10, loopDistance > 0 else { return }
      let duration = max(Double(loopDistance) / 32.0, 2.5)
      while !Task.isCancelled {
        try? await Task.sleep(for: .seconds(1.8))
        guard !Task.isCancelled else { break }
        withAnimation(.linear(duration: duration)) {
          offset = -loopDistance
        }
        try? await Task.sleep(for: .seconds(duration))
        guard !Task.isCancelled else { break }
        var resetTx = Transaction()
        resetTx.disablesAnimations = true
        withTransaction(resetTx) {
          offset = 0
        }
      }
    }
  }
}
