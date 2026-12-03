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

  @State
  private var centerMode: CenterMode = .artwork

  private var isSleepTimerActive: Bool {
    _ = themeState.entityMutationRevision
    _ = playerState.isPlaying
    return appDelegate.sleepTimer != nil || playerState.player.isShouldPauseAfterFinishedPlaying
  }

  var body: some View {
    ZStack {
      ambientBackground

      VStack(spacing: 16) {
        headerBar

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

        if centerMode != .queue {
          trackInfoRow
        }

        PlayerScrubberView()

        if let playable = playerState.currentlyPlaying, let quality = playerState.audioQualitySummary {
          Button {
            coordinator.openInfo(for: playable)
          } label: {
            Text(quality)
              .font(.caption2.weight(.semibold).monospacedDigit())
              .foregroundStyle(.secondary)
              .padding(.horizontal, 10)
              .padding(.vertical, 3)
              .background(.ultraThinMaterial, in: Capsule())
          }
          .buttonStyle(.plain)
          .accessibilityLabel("Audio quality: \(quality). Show info.")
        }

        transportControls

        bottomUtilityBar
      }
      .padding(.horizontal, 24)
      .padding(.top, 16)
      .padding(.bottom, 20)
    }
    .presentationDragIndicator(.visible)
    .presentationCornerRadius(28)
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

  @ViewBuilder
  private var ambientBackground: some View {
    if reduceTransparency {
      Color(.systemBackground).ignoresSafeArea()
    } else {
      ZStack {
        Color(.systemBackground)
        if let playable = playerState.currentlyPlaying {
          EntityArtworkView(entity: playable, cornerRadius: 0)
            .scaledToFill()
            .blur(radius: 75)
            .opacity(0.38)
            .ignoresSafeArea()
        }
        Rectangle()
          .fill(.ultraThinMaterial)
          .ignoresSafeArea()
      }
      .ignoresSafeArea()
    }
  }

  // MARK: - Header Bar

  private var headerBar: some View {
    HStack {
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
        HStack(spacing: 5) {
          Image(systemName: playerState.playerMode == .music ? "music.note" : "mic.fill")
          Text(playerState.playerMode == .music ? "Music" : "Podcast")
        }
        .font(.caption.weight(.semibold))
        .foregroundStyle(.secondary)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(.ultraThinMaterial, in: Capsule())
      }

      Spacer()

      if !playerState.contextName.isEmpty {
        Text(playerState.contextName)
          .font(.caption.weight(.medium))
          .foregroundStyle(.secondary)
          .lineLimit(1)
      }

      Spacer()

      Button {
        dismiss()
      } label: {
        Image(systemName: "chevron.down.circle.fill")
          .font(.title2)
          .foregroundStyle(.secondary)
      }
      .buttonStyle(.plain)
      .accessibilityLabel("Close Player")
    }
  }

  // MARK: - Artwork Stage

  private var artworkStage: some View {
    VStack(spacing: 14) {
      Spacer(minLength: 4)

      Group {
        if let playable = playerState.currentlyPlaying {
          EntityArtworkView(entity: playable, cornerRadius: 16)
        } else {
          EntityArtworkView(
            artworkType: playerState.playerMode == .music ? .song : .podcastEpisode,
            cornerRadius: 16
          )
        }
      }
      .frame(maxWidth: 320, maxHeight: 320)
      .scaleEffect(playerState.isPlaying ? 1.0 : 0.92)
      .shadow(
        color: .black.opacity(playerState.isPlaying ? 0.28 : 0.14),
        radius: playerState.isPlaying ? 24 : 12,
        y: playerState.isPlaying ? 12 : 6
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
        Text(playerState.displayTitle)
          .font(.title3.bold())
          .lineLimit(1)

        if let song = playerState.currentlyPlaying?.asSong {
          HStack(spacing: 4) {
            if let artist = song.artist {
              Button {
                coordinator.openInLibrary(.artist(artist.managedObject.objectID))
              } label: {
                Text(artist.name)
                  .font(.subheadline)
                  .foregroundStyle(.secondary)
                  .lineLimit(1)
              }
              .buttonStyle(.plain)
            } else if !playerState.displaySubtitle.isEmpty {
              Text(playerState.displaySubtitle)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            }

            if let album = song.album {
              Text("·")
                .font(.subheadline)
                .foregroundStyle(.tertiary)
              Button {
                coordinator.openInLibrary(
                  .album(album.managedObject.objectID, scrollToSongID: song.managedObject.objectID)
                )
              } label: {
                Text(album.name)
                  .font(.subheadline)
                  .foregroundStyle(.secondary)
                  .lineLimit(1)
              }
              .buttonStyle(.plain)
            }
          }
        } else if let episode = playerState.currentlyPlaying?.asPodcastEpisode {
          HStack(spacing: 6) {
            if let podcast = episode.podcast {
              Button {
                coordinator.openInLibrary(
                  .podcast(podcast.managedObject.objectID, scrollToEpisodeID: episode.managedObject.objectID)
                )
              } label: {
                Text(podcast.title)
                  .font(.subheadline)
                  .foregroundStyle(.secondary)
                  .lineLimit(1)
              }
              .buttonStyle(.plain)
            } else if !playerState.displaySubtitle.isEmpty {
              Text(playerState.displaySubtitle)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(1)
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
          Text(playerState.displaySubtitle)
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .lineLimit(1)
        }
      }

      Spacer(minLength: 8)

      if playerState.isFavoritable, !themeState.isOfflineMode {
        Button {
          Task { await playerState.toggleCurrentFavorite() }
        } label: {
          Image(systemName: playerState.isFavorite ? "heart.fill" : "heart")
            .font(.title3)
            .foregroundStyle(playerState.isFavorite ? .pink : .secondary)
            .symbolEffect(.bounce, value: playerState.isFavorite)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(playerState.isFavorite ? "Unfavorite" : "Favorite")
      }

      if let playable = playerState.currentlyPlaying {
        Menu {
          EntityMenuContent(container: playable)
          Divider()
          Button {
            withAnimation {
              centerMode = centerMode == .visualizer ? .artwork : .visualizer
            }
          } label: {
            Label(
              centerMode == .visualizer ? "Show Artwork" : "Audio Visualizer",
              systemImage: "waveform"
            )
          }
        } label: {
          Image(systemName: "ellipsis.circle.fill")
            .font(.title3)
            .foregroundStyle(.secondary)
        }
      }
    }
  }

  // MARK: - Transport Controls

  private var transportControls: some View {
    HStack(spacing: 28) {
      if themeState.isShowMusicPlayerSkipButtons, playerState.playerMode == .music {
        Button {
          playerState.skipBackward()
        } label: {
          Image(systemName: "gobackward.10")
            .font(.title3)
        }
        .buttonStyle(.plain)
        .disabled(!playerState.player.isSkipAvailable)
      }

      Button {
        playerState.playPreviousOrReplay()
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
          .font(.system(size: 46, weight: .semibold))
          .frame(width: 64, height: 64)
          .contentShape(Circle())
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

      if themeState.isShowMusicPlayerSkipButtons, playerState.playerMode == .music {
        Button {
          playerState.skipForward()
        } label: {
          Image(systemName: "goforward.10")
            .font(.title3)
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
      Button {
        withAnimation(.easeInOut(duration: 0.2)) {
          centerMode = centerMode == .lyrics ? .artwork : .lyrics
        }
      } label: {
        Image(systemName: "quote.bubble")
          .font(.title3)
          .foregroundStyle(centerMode == .lyrics ? themeState.accentColor : .secondary)
          .frame(width: 44, height: 36)
      }
      .buttonStyle(.plain)
      .disabled(playerState.playerMode != .music || playerState.isLiveRadio)
      .accessibilityLabel("Lyrics")

      Spacer()

      AirPlayRoutePickerView()
        .frame(width: 44, height: 36)

      Spacer()

      Menu {
        if playerState.playerMode == .music {
          if themeState.isPlayerShuffleButtonEnabled {
            Button {
              playerState.toggleShuffle()
            } label: {
              Label(
                playerState.isShuffle ? "Shuffle: On" : "Shuffle: Off",
                systemImage: "shuffle"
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
          .font(.title3)
          .foregroundStyle(isSleepTimerActive ? themeState.accentColor : .secondary)
          .frame(width: 44, height: 36)
      }

      Spacer()

      Button {
        withAnimation(.easeInOut(duration: 0.2)) {
          centerMode = centerMode == .queue ? .artwork : .queue
        }
      } label: {
        Image(systemName: "list.bullet")
          .font(.title3)
          .foregroundStyle(centerMode == .queue ? themeState.accentColor : .secondary)
          .frame(width: 44, height: 36)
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
