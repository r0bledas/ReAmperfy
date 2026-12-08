//
//  GenreDetailView.swift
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

struct GenreDetailView: View {
  enum Segment: String, CaseIterable {
    case albums = "Albums"
    case artists = "Artists"
    case songs = "Songs"
  }

  let account: Account
  let genre: Genre

  @Environment(AppCoordinator.self)
  private var coordinator
  @Environment(PlayerState.self)
  private var playerState
  @Environment(AppThemeState.self)
  private var themeState

  @State
  private var segment: Segment = .albums
  @State
  private var albumsObserver = FetchedResultsObserver<AlbumMO>()
  @State
  private var artistsObserver = FetchedResultsObserver<ArtistMO>()
  @State
  private var songsObserver = FetchedResultsObserver<SongMO>()
  @State
  private var albumsFRC: GenreAlbumsFetchedResultsController?
  @State
  private var artistsFRC: GenreArtistsFetchedResultsController?
  @State
  private var songsFRC: GenreSongsFetchedResultsController?
  @State
  private var searchText = ""
  @State
  private var hasLoadedLocal = false

  private var albums: [Album] { albumsObserver.objects.map { Album(managedObject: $0) } }
  private var artists: [Artist] { artistsObserver.objects.map { Artist(managedObject: $0) } }
  private var songs: [Song] { songsObserver.objects.map { Song(managedObject: $0) } }

  var body: some View {
    List {
      Section {
        VStack(spacing: 12) {
          PlayShuffleActionBar(
            isPlayEnabled: !contextSongs.isEmpty,
            isShuffleEnabled: !contextSongs.isEmpty,
            onPlay: {
              EntityActionCoordinator.play(
                container: genre,
                customContext: PlayContext(containable: genre, playables: contextSongs),
                playerState: playerState
              )
            },
            onShuffle: {
              EntityActionCoordinator.playShuffled(
                container: genre,
                customContext: PlayContext(containable: genre, playables: contextSongs),
                playerState: playerState
              )
            }
          )

          Picker("Section", selection: $segment) {
            ForEach(Segment.allCases, id: \.self) { seg in
              Text(seg.rawValue).tag(seg)
            }
          }
          .pickerStyle(.segmented)
        }
        .listRowSeparator(.hidden)
      }

      switch segment {
      case .albums:
        if !hasLoadedLocal && albums.isEmpty {
          SkeletonBackboneRows(count: 6, showArtwork: true)
        } else if albums.isEmpty {
          ContentUnavailableView("No Albums", systemImage: "square.stack")
            .listRowSeparator(.hidden)
        } else {
          ForEach(albums, id: \.managedObject.objectID) { album in
            AlbumRowView(album: album)
              .onTapGesture {
                coordinator.navigate(to: .album(album.managedObject.objectID))
              }
          }
        }
      case .artists:
        if !hasLoadedLocal && artists.isEmpty {
          SkeletonBackboneRows(count: 6, showArtwork: true)
        } else if artists.isEmpty {
          ContentUnavailableView("No Artists", systemImage: "music.mic")
            .listRowSeparator(.hidden)
        } else {
          ForEach(artists, id: \.managedObject.objectID) { artist in
            ArtistRowView(artist: artist)
              .onTapGesture {
                coordinator.navigate(to: .artist(artist.managedObject.objectID))
              }
          }
        }
      case .songs:
        if !hasLoadedLocal && songs.isEmpty {
          SkeletonBackboneRows(count: 6, showArtwork: true)
        } else if songs.isEmpty {
          ContentUnavailableView("No Songs", systemImage: "music.note")
            .listRowSeparator(.hidden)
        } else {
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
      }
    }
    .listStyle(.plain)
    .navigationTitle(genre.name)
    .navigationBarTitleDisplayMode(.inline)
    .alwaysVisibleSearchable(text: $searchText, prompt: "Search...")
    .refreshable {
      await fetchGenre(force: true)
    }
    .toolbar {
      ToolbarItem(placement: .topBarTrailing) {
        Menu {
          EntityMenuContent(container: genre)
        } label: {
          Image(systemName: "ellipsis.circle")
        }
      }
    }
    .task {
      if albumsFRC == nil {
        await Task.yield()
        let alFRC = GenreAlbumsFetchedResultsController(
          for: genre,
          coreDataCompanion: appDelegate.storage.main,
          isGroupedInAlphabeticSections: false
        )
        alFRC.fetchResultsController.fetchRequest.fetchBatchSize = 40
        let arFRC = GenreArtistsFetchedResultsController(
          for: genre,
          coreDataCompanion: appDelegate.storage.main,
          isGroupedInAlphabeticSections: false
        )
        arFRC.fetchResultsController.fetchRequest.fetchBatchSize = 40
        let soFRC = GenreSongsFetchedResultsController(
          for: genre,
          coreDataCompanion: appDelegate.storage.main,
          isGroupedInAlphabeticSections: false
        )
        soFRC.fetchResultsController.fetchRequest.fetchBatchSize = 60
        albumsFRC = alFRC
        artistsFRC = arFRC
        songsFRC = soFRC
        albumsObserver.attach(to: alFRC, fetchImmediately: false)
        artistsObserver.attach(to: arFRC, fetchImmediately: false)
        songsObserver.attach(to: soFRC, fetchImmediately: false)
        applySearch()
        hasLoadedLocal = true
      }
      await fetchGenre(force: false)
    }
    .onChange(of: searchText) { _, _ in applySearch() }
    .onChange(of: themeState.isOfflineMode) { _, _ in applySearch() }
  }

  private var contextSongs: [AbstractPlayable] {
    songsFRC?.getContextSongs(onlyCachedSongs: themeState.isOfflineMode) ?? songs
  }

  private func playContext(for song: Song) -> PlayContext {
    let list = contextSongs
    if let idx = list.firstIndex(where: { $0 == song }) {
      return PlayContext(containable: genre, index: idx, playables: list)
    }
    return PlayContext(containable: song)
  }

  private func applySearch() {
    let offline = themeState.isOfflineMode
    albumsFRC?.search(searchText: searchText, onlyCached: offline)
    artistsFRC?.search(searchText: searchText, onlyCached: offline)
    songsFRC?.search(searchText: searchText, onlyCachedSongs: offline)
    albumsObserver.syncFromController()
    artistsObserver.syncFromController()
    songsObserver.syncFromController()
  }

  private func fetchGenre(force: Bool) async {
    guard appDelegate.storage.settings.user.isOnlineMode else { return }
    let key = "genre-\(genre.managedObject.objectID)"
    await RefreshCoordinator.shared.refreshIfNeeded(key: key, cooldown: 120, force: force) {
      do {
        let meta = appDelegate.getMeta(account.info)
        try await genre.fetch(
          storage: appDelegate.storage,
          librarySyncer: meta.librarySyncer,
          playableDownloadManager: meta.playableDownloadManager
        )
      } catch {
        appDelegate.eventLogger.report(topic: "Genre Sync", error: error, displayPopup: false)
      }
    }
  }
}
