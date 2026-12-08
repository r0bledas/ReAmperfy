//
//  ArtistDetailView.swift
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

struct ArtistDetailView: View {
  let account: Account
  let artist: Artist

  @Environment(AppCoordinator.self)
  private var coordinator
  @Environment(PlayerState.self)
  private var playerState
  @Environment(AppThemeState.self)
  private var themeState

  @State
  private var albumsObserver = FetchedResultsObserver<AlbumMO>()
  @State
  private var songsObserver = FetchedResultsObserver<SongMO>()
  @State
  private var albumsFRC: ArtistAlbumsItemsFetchedResultsController?
  @State
  private var songsFRC: ArtistSongsItemsFetchedResultsController?
  @State
  private var searchText = ""
  @State
  private var onlyCached = false
  @State
  private var hasLoadedLocal = false

  private var albums: [Album] {
    albumsObserver.objects.map { Album(managedObject: $0) }
  }

  private var songs: [Song] {
    songsObserver.objects.map { Song(managedObject: $0) }
  }

  var body: some View {
    List {
      Section {
        headerView
          .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 16, trailing: 16))
          .listRowSeparator(.hidden)
          .listRowBackground(Color.clear)
      }

      if !albums.isEmpty {
        Section("Albums") {
          ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(alignment: .top, spacing: 14) {
              ForEach(albums, id: \.managedObject.objectID) { album in
                MediaCardView(container: album, width: 144)
                  .onTapGesture {
                    coordinator.navigate(to: .album(album.managedObject.objectID))
                  }
              }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 4)
          }
          .listRowInsets(EdgeInsets())
          .listRowSeparator(.hidden)
        }
      }

      if !hasLoadedLocal && albums.isEmpty && songs.isEmpty {
        Section {
          SkeletonBackboneRows(count: 6, showArtwork: true)
        }
      } else if !songs.isEmpty {
        Section("Songs") {
          ForEach(songs, id: \.managedObject.objectID) { song in
            SongRowView(
              song: song,
              showTrackNumber: false,
              showArtwork: true,
              onTap: {
                EntityActionCoordinator.play(
                  container: song,
                  customContext: playContext(for: song),
                  playerState: playerState
                )
              }
            )
          }
        }
      } else if albums.isEmpty {
        ContentUnavailableView {
          Label("No Content", systemImage: "music.mic")
        } description: {
          Text("Pull to refresh to load albums and songs.")
        }
        .listRowSeparator(.hidden)
      }
    }
    .listStyle(.plain)
    .navigationTitle(artist.name)
    .navigationBarTitleDisplayMode(.inline)
    .alwaysVisibleSearchable(text: $searchText, prompt: "Search...")
    .refreshable {
      await fetchArtist(force: true)
    }
    .toolbar {
      ToolbarItem(placement: .topBarTrailing) {
        let _ = themeState.entityMutationRevision
        HStack(spacing: 12) {
          if !themeState.isOfflineMode, artist.isFavoritable {
            Button {
              Task { await EntityActionCoordinator.toggleFavorite(container: artist) }
            } label: {
              Image(systemName: artist.isFavorite ? "heart.fill" : "heart")
                .foregroundStyle(artist.isFavorite ? Color.primary : Color.secondary)
            }
            .accessibilityLabel(artist.isFavorite ? "Unfavorite Artist" : "Favorite Artist")
          }

          Menu {
            if !themeState.isOfflineMode {
              Toggle(isOn: $onlyCached) {
                Label("Downloaded Only", systemImage: "arrow.down.circle")
              }
              Divider()
            }
            EntityMenuContent(container: artist)
          } label: {
            Image(systemName: "ellipsis.circle")
          }
        }
      }
    }
    .task {
      if albumsFRC == nil {
        await Task.yield()
        onlyCached = themeState.isOfflineMode
        let aFRC = ArtistAlbumsItemsFetchedResultsController(
          for: artist,
          coreDataCompanion: appDelegate.storage.main,
          isGroupedInAlphabeticSections: false
        )
        aFRC.fetchResultsController.fetchRequest.fetchBatchSize = 40
        let sFRC = ArtistSongsItemsFetchedResultsController(
          for: artist,
          displayFilter: appDelegate.storage.settings.user.artistsFilterSetting,
          coreDataCompanion: appDelegate.storage.main,
          isGroupedInAlphabeticSections: false
        )
        sFRC.fetchResultsController.fetchRequest.fetchBatchSize = 60
        albumsFRC = aFRC
        songsFRC = sFRC
        albumsObserver.attach(to: aFRC, fetchImmediately: false)
        songsObserver.attach(to: sFRC, fetchImmediately: false)
        applySearch()
        hasLoadedLocal = true
      }
      await fetchArtist(force: false)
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
      EntityArtworkView(container: artist, isCircular: true)
        .frame(width: 160, height: 160)
        .shadow(color: .black.opacity(0.15), radius: 12, y: 5)

      VStack(spacing: 4) {
        Text(artist.name)
          .font(.title2.bold())
          .multilineTextAlignment(.center)

        Text(metadataLine)
          .font(.caption)
          .foregroundStyle(.secondary)
      }

      if themeState.isShowRating, !themeState.isOfflineMode {
        StarRatingPickerView(rating: artist.rating) { newRating in
          Task {
            await EntityActionCoordinator.setRating(container: artist, rating: newRating)
          }
        }
      }

      PlayShuffleActionBar(
        isPlayEnabled: !contextSongs.isEmpty,
        isShuffleEnabled: !contextSongs.isEmpty,
        onPlay: {
          EntityActionCoordinator.play(
            container: artist,
            customContext: PlayContext(containable: artist, playables: contextSongs),
            playerState: playerState
          )
        },
        onShuffle: {
          EntityActionCoordinator.playShuffled(
            container: artist,
            customContext: PlayContext(containable: artist, playables: contextSongs),
            playerState: playerState
          )
        }
      )
    }
    .frame(maxWidth: .infinity)
  }

  private var metadataLine: String {
    var parts: [String] = []
    if artist.albumCount > 0 {
      parts.append("\(artist.albumCount) \(artist.albumCount == 1 ? "Album" : "Albums")")
    }
    if artist.songCount > 0 {
      parts.append("\(artist.songCount) \(artist.songCount == 1 ? "Song" : "Songs")")
    }
    if artist.duration > 0 {
      parts.append(artist.duration.asDurationShortString)
    }
    return parts.joined(separator: " · ")
  }

  private var contextSongs: [AbstractPlayable] {
    songsFRC?.getContextSongs(onlyCachedSongs: themeState.isOfflineMode || onlyCached) ?? songs
  }

  private func playContext(for song: Song) -> PlayContext? {
    let list = contextSongs
    guard let idx = list.firstIndex(where: { $0 == song }) else { return nil }
    return PlayContext(containable: artist, index: idx, playables: list)
  }

  private func applySearch() {
    let effectiveCached = themeState.isOfflineMode || onlyCached
    albumsFRC?.search(searchText: searchText, onlyCached: effectiveCached)
    songsFRC?.search(searchText: searchText, onlyCachedSongs: effectiveCached)
    albumsObserver.syncFromController()
    songsObserver.syncFromController()
  }

  private func fetchArtist(force: Bool) async {
    guard appDelegate.storage.settings.user.isOnlineMode else { return }
    let key = "artist-\(artist.managedObject.objectID)"
    await RefreshCoordinator.shared.refreshIfNeeded(key: key, cooldown: 120, force: force) {
      do {
        let meta = appDelegate.getMeta(account.info)
        try await artist.fetch(
          storage: appDelegate.storage,
          librarySyncer: meta.librarySyncer,
          playableDownloadManager: meta.playableDownloadManager
        )
      } catch {
        appDelegate.eventLogger.report(topic: "Artist Sync", error: error, displayPopup: false)
      }
    }
  }
}
