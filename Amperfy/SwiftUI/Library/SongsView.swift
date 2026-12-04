//
//  SongsView.swift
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

struct SongsView: View {
  let account: Account
  let category: DisplayCategoryFilter

  @Environment(PlayerState.self)
  private var playerState
  @Environment(AppThemeState.self)
  private var themeState

  @State
  private var observer = FetchedResultsObserver<SongMO>()
  @State
  private var fetchedController: SongsFetchedResultsController?
  @State
  private var searchText = ""
  @State
  private var onlyCached = false
  @State
  private var sortType: SongElementSortType = .defaultValue

  private var songs: [Song] {
    observer.objects.map { Song(managedObject: $0) }
  }

  var body: some View {
    Group {
      if songs.isEmpty {
        ContentUnavailableView {
          Label("No Songs", systemImage: "music.note")
        } description: {
          Text(searchText.isEmpty ? "No songs match the current filter." : "No songs match \"\(searchText)\".")
        } actions: {
          if searchText.isEmpty, !themeState.isOfflineMode {
            Button("Refresh") {
              Task { await syncFromRemote(force: true) }
            }
            .buttonStyle(.bordered)
          }
        }
      } else {
        List {
          Section {
            PlayShuffleActionBar(
              isPlayEnabled: !songs.isEmpty,
              isShuffleEnabled: !songs.isEmpty,
              onPlay: {
                let slice = Array(songs.prefix(playerState.player.maxSongsToAddOnce))
                playerState.play(context: PlayContext(
                  name: category == .favorites ? "Favorite Songs" : "Songs",
                  playables: slice
                ))
              },
              onShuffle: {
                let slice = Array(songs.prefix(playerState.player.maxSongsToAddOnce))
                playerState.playShuffled(context: PlayContext(
                  name: category == .favorites ? "Favorite Songs" : "Songs",
                  playables: slice
                ))
              }
            )
            .listRowSeparator(.hidden)
          }

          ForEach(Array(songs.enumerated()), id: \.element.managedObject.objectID) { idx, song in
            SongRowView(
              song: song,
              showTrackNumber: false,
              showArtwork: true,
              customPlayContext: windowedContext(at: idx)
            )
          }
        }
        .listStyle(.plain)
        .refreshable {
          await syncFromRemote(force: true)
        }
      }
    }
    .navigationTitle(category == .favorites ? "Favorite Songs" : "Songs")
    .navigationBarTitleDisplayMode(.inline)
    .searchable(text: $searchText, prompt: "Search Songs")
    .toolbar {
      ToolbarItem(placement: .principal) {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
          Text(category == .favorites ? "Favorite Songs" : "Songs")
            .font(.headline)
          if !songs.isEmpty {
            Text(songs.count.formatted())
              .font(.subheadline.weight(.medium).monospacedDigit())
              .foregroundStyle(.secondary)
          }
        }
      }
      ToolbarItem(placement: .topBarTrailing) {
        Menu {
          Picker("Sort By", selection: $sortType) {
            Text("Name").tag(SongElementSortType.name)
            Text("Recently Added").tag(SongElementSortType.addedDate)
            if category == .favorites {
              Text("Starred Date").tag(SongElementSortType.starredDate)
            }
            Text("Rating").tag(SongElementSortType.rating)
            Text("Duration").tag(SongElementSortType.duration)
          }

          if !themeState.isOfflineMode {
            Toggle(isOn: $onlyCached) {
              Label("Downloaded Only", systemImage: "arrow.down.circle")
            }
          }
        } label: {
          Image(systemName: "arrow.up.arrow.down")
        }
        .accessibilityLabel("Sort and Filter Songs")
      }
    }
    .onAppear {
      if fetchedController == nil {
        sortType = category == .favorites
          ? appDelegate.storage.settings.user.favoriteSongSortSetting
          : appDelegate.storage.settings.user.songsSortSetting
        onlyCached = themeState.isOfflineMode
        rebuildController()
      }
    }
    .task {
      if category == .favorites {
        await syncFromRemote(force: false)
      }
    }
    .onChange(of: searchText) { _, _ in applySearch() }
    .onChange(of: onlyCached) { _, _ in applySearch() }
    .onChange(of: themeState.isOfflineMode) { _, newValue in
      onlyCached = newValue
      applySearch()
    }
    .onChange(of: sortType) { _, newValue in
      if category == .favorites {
        appDelegate.storage.settings.user.favoriteSongSortSetting = newValue
      } else {
        appDelegate.storage.settings.user.songsSortSetting = newValue
      }
      rebuildController()
    }
  }

  private func windowedContext(at index: Int) -> PlayContext {
    let window = PlayContext.window(
      count: songs.count,
      index: index,
      maxCount: playerState.player.maxSongsToAddOnce
    )
    let slice = Array(songs[window.range])
    return PlayContext(
      name: category == .favorites ? "Favorite Songs" : "Songs",
      index: window.index,
      playables: slice
    )
  }

  private func rebuildController() {
    let frc = SongsFetchedResultsController(
      coreDataCompanion: appDelegate.storage.main,
      account: account,
      sortType: sortType,
      isGroupedInAlphabeticSections: false
    )
    fetchedController = frc
    observer.attach(to: frc, fetchImmediately: false)
    applySearch()
  }

  private func applySearch() {
    let effectiveCached = themeState.isOfflineMode || onlyCached
    fetchedController?.search(
      searchText: searchText,
      onlyCachedSongs: effectiveCached,
      displayFilter: category
    )
    observer.syncFromController()
  }

  private func syncFromRemote(force: Bool) async {
    guard appDelegate.storage.settings.user.isOnlineMode else { return }
    let key = "songs-\(category)-\(account.info.ident)"
    await RefreshCoordinator.shared.refreshIfNeeded(key: key, cooldown: 90, force: force) {
      let meta = appDelegate.getMeta(account.info)
      do {
        if category == .favorites {
          try await meta.librarySyncer.syncFavoriteLibraryElements()
        } else {
          try await AutoDownloadLibrarySyncer(
            storage: appDelegate.storage,
            account: account,
            librarySyncer: meta.librarySyncer,
            playableDownloadManager: meta.playableDownloadManager
          ).syncNewestLibraryElements()
        }
      } catch {
        appDelegate.eventLogger.report(topic: "Songs Sync", error: error, displayPopup: false)
      }
    }
  }
}
