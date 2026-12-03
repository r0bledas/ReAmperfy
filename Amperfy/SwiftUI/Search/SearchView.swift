//
//  SearchView.swift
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

struct SearchView: View {
  let account: Account

  @Environment(AppCoordinator.self)
  private var coordinator
  @Environment(PlayerState.self)
  private var playerState
  @Environment(AppThemeState.self)
  private var themeState

  @State
  private var viewModel: SearchViewModel?
  @State
  private var isSearchPresented = false

  var body: some View {
    Group {
      if let vm = viewModel {
        if vm.isQueryEmpty {
          if vm.history.isEmpty {
            ContentUnavailableView(
              "Search Your Library",
              systemImage: "magnifyingglass",
              description: Text("Find artists, albums, playlists, and songs.")
            )
          } else {
            List {
              Section {
                ForEach(vm.history, id: \.managedObject.objectID) { item in
                  if let container = item.searchedPlayableContainable {
                    historyRow(for: container, vm: vm)
                  }
                }
              } header: {
                HStack {
                  Text("Recently Searched")
                  Spacer()
                  Button("Clear") {
                    vm.clearHistory()
                  }
                  .font(.subheadline)
                }
              }
            }
            .listStyle(.plain)
          }
        } else if !vm.hasResults && vm.isSearchingLocal {
          ProgressView("Searching…")
        } else if !vm.hasResults && !vm.isSearchingRemote {
          ContentUnavailableView.search(text: vm.query)
        } else {
          List {
            if vm.isSearchingRemote {
              HStack(spacing: 10) {
                ProgressView()
                Text("Searching server…")
                  .font(.subheadline)
                  .foregroundStyle(.secondary)
              }
              .listRowSeparator(.hidden)
            }

            if !vm.artists.isEmpty {
              Section("Artists") {
                ForEach(vm.artists, id: \.managedObject.objectID) { artist in
                  ArtistRowView(artist: artist)
                    .onTapGesture {
                      vm.recordHistory(for: artist)
                      coordinator.navigate(to: .artist(artist.managedObject.objectID))
                    }
                }
              }
            }

            if !vm.albums.isEmpty {
              Section("Albums") {
                ForEach(vm.albums, id: \.managedObject.objectID) { album in
                  AlbumRowView(album: album)
                    .onTapGesture {
                      vm.recordHistory(for: album)
                      coordinator.navigate(to: .album(album.managedObject.objectID))
                    }
                }
              }
            }

            if !vm.playlists.isEmpty {
              Section("Playlists") {
                ForEach(vm.playlists, id: \.managedObject.objectID) { playlist in
                  PlaylistRowView(playlist: playlist)
                    .onTapGesture {
                      vm.recordHistory(for: playlist)
                      coordinator.navigate(to: .playlist(playlist.managedObject.objectID))
                    }
                }
              }
            }

            if !vm.songs.isEmpty {
              Section("Songs") {
                ForEach(vm.songs, id: \.managedObject.objectID) { song in
                  SongRowView(song: song, showTrackNumber: false, showArtwork: true) {
                    vm.recordHistory(for: song)
                    EntityActionCoordinator.play(container: song, playerState: playerState)
                  }
                }
              }
            }
          }
          .listStyle(.plain)
        }
      } else {
        ProgressView()
      }
    }
    .navigationTitle("Search")
    .toolbar {
      ToolbarItem(placement: .topBarLeading) {
        AccountToolbarButton()
      }
    }
    .searchable(
      text: Binding(
        get: { viewModel?.query ?? "" },
        set: { viewModel?.query = $0 }
      ),
      isPresented: $isSearchPresented,
      prompt: "Artists, Albums, Playlists, Songs"
    )
    .searchScopes(
      Binding(
        get: { themeState.isOfflineMode ? .cached : (viewModel?.scope ?? .all) },
        set: { viewModel?.scope = $0 }
      )
    ) {
      if !themeState.isOfflineMode {
        Text(SearchViewModel.Scope.all.rawValue).tag(SearchViewModel.Scope.all)
      }
      Text(SearchViewModel.Scope.cached.rawValue).tag(SearchViewModel.Scope.cached)
    }
    .onAppear {
      if viewModel == nil {
        viewModel = SearchViewModel(account: account)
      }
      if coordinator.isSearchFocused {
        isSearchPresented = true
        coordinator.isSearchFocused = false
      }
    }
    .onChange(of: coordinator.isSearchFocused) { _, focused in
      if focused {
        isSearchPresented = true
        coordinator.isSearchFocused = false
      }
    }
    .onChange(of: viewModel?.query) { _, _ in
      viewModel?.scheduleSearch()
    }
    .onChange(of: viewModel?.scope) { _, _ in
      viewModel?.scheduleSearch()
    }
    .onChange(of: themeState.isOfflineMode) { _, _ in
      viewModel?.scheduleSearch()
    }
  }

  @ViewBuilder
  private func historyRow(for container: PlayableContainable, vm: SearchViewModel) -> some View {
    if let song = container as? Song {
      SongRowView(song: song, showTrackNumber: false, showArtwork: true) {
        vm.recordHistory(for: song)
        EntityActionCoordinator.play(container: song, playerState: playerState)
      }
    } else if let album = container as? Album {
      AlbumRowView(album: album)
        .onTapGesture {
          vm.recordHistory(for: album)
          coordinator.navigate(to: .album(album.managedObject.objectID))
        }
    } else if let artist = container as? Artist {
      ArtistRowView(artist: artist)
        .onTapGesture {
          vm.recordHistory(for: artist)
          coordinator.navigate(to: .artist(artist.managedObject.objectID))
        }
    } else if let playlist = container as? Playlist {
      PlaylistRowView(playlist: playlist)
        .onTapGesture {
          vm.recordHistory(for: playlist)
          coordinator.navigate(to: .playlist(playlist.managedObject.objectID))
        }
    } else if let genre = container as? Genre {
      GenreRowView(genre: genre)
        .onTapGesture {
          vm.recordHistory(for: genre)
          coordinator.navigate(to: .genre(genre.managedObject.objectID))
        }
    } else if let podcast = container as? Podcast {
      PodcastRowView(podcast: podcast)
        .onTapGesture {
          vm.recordHistory(for: podcast)
          coordinator.navigate(to: .podcast(podcast.managedObject.objectID))
        }
    } else if let radio = container as? Radio {
      RadioRowView(radio: radio)
    }
  }
}
