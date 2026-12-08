//
//  AlbumDetailView.swift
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
import CoreData
import SwiftUI

struct AlbumDetailView: View {
  let account: Account
  let album: Album
  var scrollToSongID: NSManagedObjectID?

  @Environment(AppCoordinator.self)
  private var coordinator
  @Environment(PlayerState.self)
  private var playerState
  @Environment(AppThemeState.self)
  private var themeState

  @State
  private var observer = FetchedResultsObserver<SongMO>()
  @State
  private var fetchedController: AlbumSongsFetchedResultsController?
  @State
  private var searchText = ""
  @State
  private var onlyCached = false
  @State
  private var didScrollToInitialSong = false
  @State
  private var hasLoadedLocal = false

  private var songs: [Song] {
    observer.objects.map { Song(managedObject: $0) }
  }

  private var discGroups: [(disc: Int, songs: [Song])] {
    let grouped = Dictionary(grouping: songs) { max($0.discNumber ?? 1, 1) }
    return grouped.keys.sorted().map { ($0, grouped[$0] ?? []) }
  }

  var body: some View {
    ScrollViewReader { proxy in
      List {
        Section {
          headerView
            .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 16, trailing: 16))
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
        }

        if !hasLoadedLocal && songs.isEmpty {
          Section {
            SkeletonBackboneRows(
              count: min(max(album.songCount, 4), 8),
              showArtwork: themeState.isAlwaysShowSongArtwork
            )
          }
        } else if songs.isEmpty {
          ContentUnavailableView {
            Label("No Songs", systemImage: "music.note")
          } description: {
            Text(onlyCached || themeState.isOfflineMode ? "No downloaded songs in this album." : "Pull to refresh to sync songs.")
          }
          .listRowSeparator(.hidden)
        } else if discGroups.count > 1 {
          ForEach(discGroups, id: \.disc) { group in
            Section("Disc \(group.disc)") {
              ForEach(group.songs, id: \.managedObject.objectID) { song in
                songRow(for: song)
                  .id(song.managedObject.objectID)
              }
            }
          }
        } else {
          Section {
            ForEach(songs, id: \.managedObject.objectID) { song in
              songRow(for: song)
                .id(song.managedObject.objectID)
            }
          }
        }
      }
      .listStyle(.plain)
      .alwaysVisibleSearchable(text: $searchText, prompt: "Search...")
      .refreshable {
        await fetchAlbum(force: true)
      }
      .onChange(of: observer.revision) { _, _ in
        if !didScrollToInitialSong,
           let targetID = scrollToSongID,
           songs.contains(where: { $0.managedObject.objectID == targetID }) {
          didScrollToInitialSong = true
          withAnimation {
            proxy.scrollTo(targetID, anchor: .center)
          }
        }
      }
    }
    .navigationTitle(album.name)
    .navigationBarTitleDisplayMode(.inline)
    .toolbar {
      ToolbarItem(placement: .topBarTrailing) {
        let _ = themeState.entityMutationRevision
        HStack(spacing: 12) {
          if !themeState.isOfflineMode, album.isFavoritable {
            Button {
              Task { await EntityActionCoordinator.toggleFavorite(container: album) }
            } label: {
              Image(systemName: album.isFavorite ? "heart.fill" : "heart")
                .foregroundStyle(album.isFavorite ? Color.primary : Color.secondary)
            }
            .accessibilityLabel(album.isFavorite ? "Unfavorite Album" : "Favorite Album")
          }

          Menu {
            if !themeState.isOfflineMode {
              Toggle(isOn: $onlyCached) {
                Label("Downloaded Only", systemImage: "arrow.down.circle")
              }
              Divider()
            }
            EntityMenuContent(container: album)
          } label: {
            Image(systemName: "ellipsis.circle")
          }
        }
      }
    }
    .task {
      if fetchedController == nil {
        await Task.yield()
        onlyCached = themeState.isOfflineMode
        let frc = AlbumSongsFetchedResultsController(
          forAlbum: album,
          coreDataCompanion: appDelegate.storage.main,
          isGroupedInAlphabeticSections: true
        )
        frc.fetchResultsController.fetchRequest.fetchBatchSize = 60
        fetchedController = frc
        observer.attach(to: frc, fetchImmediately: false)
        applySearch()
        hasLoadedLocal = true
      }
      await fetchAlbum(force: false)
    }
    .onChange(of: searchText) { _, _ in applySearch() }
    .onChange(of: onlyCached) { _, _ in applySearch() }
    .onChange(of: themeState.isOfflineMode) { _, newValue in
      onlyCached = newValue
      applySearch()
    }
  }

  private var headerView: some View {
    let _ = themeState.entityMutationRevision
    return VStack(spacing: 14) {
      EntityArtworkView(container: album, cornerRadius: 12)
        .frame(width: 220, height: 220)
        .shadow(color: .black.opacity(0.18), radius: 14, y: 6)

      VStack(spacing: 4) {
        Text(album.name)
          .font(.title2.bold())
          .multilineTextAlignment(.center)

        if let artist = album.artist {
          Button {
            coordinator.navigate(to: .artist(artist.managedObject.objectID))
          } label: {
            Text(artist.name)
              .font(.headline)
              .foregroundStyle(themeState.accentColor)
          }
          .buttonStyle(.plain)
        }

        Text(metadataLine)
          .font(.caption)
          .foregroundStyle(.secondary)
          .multilineTextAlignment(.center)
      }

      if themeState.isShowRating, !themeState.isOfflineMode {
        StarRatingPickerView(rating: album.rating) { newRating in
          Task {
            await EntityActionCoordinator.setRating(container: album, rating: newRating)
          }
        }
      }

      PlayShuffleActionBar(
        isPlayEnabled: !contextSongs.isEmpty,
        isShuffleEnabled: !contextSongs.isEmpty,
        onPlay: {
          EntityActionCoordinator.play(
            container: album,
            customContext: PlayContext(containable: album, playables: contextSongs),
            playerState: playerState
          )
        },
        onShuffle: {
          EntityActionCoordinator.playShuffled(
            container: album,
            customContext: PlayContext(containable: album, playables: contextSongs),
            playerState: playerState
          )
        }
      )
    }
    .frame(maxWidth: .infinity)
  }

  private var metadataLine: String {
    var parts: [String] = []
    if let genreName = album.genre?.name, !genreName.isEmpty {
      parts.append(genreName)
    }
    if album.year > 0 {
      parts.append("\(album.year)")
    }
    parts.append("\(album.songCount) \(album.songCount == 1 ? "Song" : "Songs")")
    if album.duration > 0 {
      parts.append(album.duration.asDurationShortString)
    }
    return parts.joined(separator: " · ")
  }

  private var contextSongs: [AbstractPlayable] {
    fetchedController?.getContextSongs(onlyCachedSongs: themeState.isOfflineMode || onlyCached) ?? songs
  }

  @ViewBuilder
  private func songRow(for song: Song) -> some View {
    SongRowView(
      song: song,
      showTrackNumber: true,
      showArtwork: false,
      onTap: {
        EntityActionCoordinator.play(
          container: song,
          customContext: playContext(for: song),
          playerState: playerState
        )
      }
    )
  }

  private func playContext(for song: Song) -> PlayContext? {
    let list = contextSongs
    guard let idx = list.firstIndex(where: { $0 == song }) else { return nil }
    return PlayContext(containable: album, index: idx, playables: list)
  }

  private func applySearch() {
    let effectiveCached = themeState.isOfflineMode || onlyCached
    fetchedController?.search(searchText: searchText, onlyCachedSongs: effectiveCached)
    observer.syncFromController()
  }

  private func fetchAlbum(force: Bool) async {
    guard appDelegate.storage.settings.user.isOnlineMode else { return }
    let key = "album-\(album.managedObject.objectID)"
    await RefreshCoordinator.shared.refreshIfNeeded(key: key, cooldown: 120, force: force) {
      do {
        let meta = appDelegate.getMeta(account.info)
        try await album.fetch(
          storage: appDelegate.storage,
          librarySyncer: meta.librarySyncer,
          playableDownloadManager: meta.playableDownloadManager
        )
      } catch {
        appDelegate.eventLogger.report(topic: "Album Sync", error: error, displayPopup: false)
      }
    }
  }
}
