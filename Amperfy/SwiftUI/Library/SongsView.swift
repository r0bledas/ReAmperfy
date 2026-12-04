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
import CoreData
import SwiftUI
import UIKit

// MARK: - SongsLibraryPreloader

/// Pre-warms and caches the default Songs `FetchedResultsObserver` when Home/MainShell loads
/// so opening the Songs shortcut or Library -> Songs is instantaneous (<1 frame).
@MainActor
final class SongsLibraryPreloader {
  static let shared = SongsLibraryPreloader()

  private var cachedAccountIdent: String?
  private var cachedSortType: SongElementSortType?
  private var cachedOnlyCached: Bool?
  private(set) var controller: SongsFetchedResultsController?
  let observer = FetchedResultsObserver<SongMO>()

  func prewarmIfNeeded(account: Account) {
    let appDel = UIApplication.shared.delegate as! AppDelegate
    let sort = appDel.storage.settings.user.songsSortSetting
    let onlyCached = appDel.storage.settings.user.isOfflineMode
    guard controller == nil
      || cachedAccountIdent != account.info.ident
      || cachedSortType != sort
      || cachedOnlyCached != onlyCached
    else { return }

    let frc = SongsFetchedResultsController(
      coreDataCompanion: appDel.storage.main,
      account: account,
      sortType: sort,
      isGroupedInAlphabeticSections: false
    )
    frc.fetchResultsController.fetchRequest.fetchBatchSize = 60
    frc.search(searchText: "", onlyCachedSongs: onlyCached, displayFilter: .all)
    controller = frc
    cachedAccountIdent = account.info.ident
    cachedSortType = sort
    cachedOnlyCached = onlyCached
    observer.attach(to: frc, fetchImmediately: false)
  }

  func matchingObserver(
    account: Account,
    category: DisplayCategoryFilter,
    sortType: SongElementSortType,
    onlyCached: Bool,
    searchText: String
  ) -> (SongsFetchedResultsController, FetchedResultsObserver<SongMO>)? {
    guard category == .all,
          searchText.isEmpty,
          let controller,
          cachedAccountIdent == account.info.ident,
          cachedSortType == sortType,
          cachedOnlyCached == onlyCached
    else { return nil }
    return (controller, observer)
  }
}

struct SongsView: View {
  let account: Account
  let category: DisplayCategoryFilter

  @Environment(PlayerState.self)
  private var playerState
  @Environment(AppThemeState.self)
  private var themeState

  @State
  private var localObserver = FetchedResultsObserver<SongMO>()
  @State
  private var fetchedController: SongsFetchedResultsController?
  @State
  private var usingPreloaded = false
  @State
  private var searchText = ""
  @State
  private var onlyCached = false
  @State
  private var sortType: SongElementSortType = .defaultValue

  private var activeObserver: FetchedResultsObserver<SongMO> {
    usingPreloaded ? SongsLibraryPreloader.shared.observer : localObserver
  }

  private var songMOs: [SongMO] {
    activeObserver.objects
  }

  var body: some View {
    Group {
      if songMOs.isEmpty {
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
              isPlayEnabled: !songMOs.isEmpty,
              isShuffleEnabled: !songMOs.isEmpty,
              onPlay: {
                playAll(shuffled: false)
              },
              onShuffle: {
                playAll(shuffled: true)
              }
            )
            .listRowSeparator(.hidden)
          }

          ForEach(songMOs, id: \.objectID) { songMO in
            let song = Song(managedObject: songMO)
            SongRowView(
              song: song,
              showTrackNumber: false,
              showArtwork: true,
              onTap: {
                playSong(songMO: songMO)
              }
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
    .searchable(text: $searchText, prompt: "Search...")
    .toolbar {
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
        let initialSort = category == .favorites
          ? appDelegate.storage.settings.user.favoriteSongSortSetting
          : appDelegate.storage.settings.user.songsSortSetting
        let initialCached = themeState.isOfflineMode
        sortType = initialSort
        onlyCached = initialCached

        if let preloaded = SongsLibraryPreloader.shared.matchingObserver(
          account: account,
          category: category,
          sortType: initialSort,
          onlyCached: initialCached,
          searchText: ""
        ) {
          fetchedController = preloaded.0
          usingPreloaded = true
        } else {
          rebuildController()
        }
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

  private func playAll(shuffled: Bool) {
    let slice = songMOs.prefix(playerState.player.maxSongsToAddOnce).map { Song(managedObject: $0) }
    guard !slice.isEmpty else { return }
    let ctx = PlayContext(
      name: category == .favorites ? "Favorite Songs" : "Songs",
      playables: slice
    )
    if shuffled {
      playerState.playShuffled(context: ctx)
    } else {
      playerState.play(context: ctx)
    }
  }

  private func playSong(songMO: SongMO) {
    let list = songMOs
    guard let index = list.firstIndex(where: { $0.objectID == songMO.objectID }) else {
      EntityActionCoordinator.play(container: Song(managedObject: songMO), playerState: playerState)
      return
    }
    let window = PlayContext.window(
      count: list.count,
      index: index,
      maxCount: playerState.player.maxSongsToAddOnce
    )
    let slice = list[window.range].map { Song(managedObject: $0) }
    let ctx = PlayContext(
      name: category == .favorites ? "Favorite Songs" : "Songs",
      index: window.index,
      playables: slice
    )
    playerState.play(context: ctx)
  }

  private func rebuildController() {
    let effectiveCached = themeState.isOfflineMode || onlyCached
    if let preloaded = SongsLibraryPreloader.shared.matchingObserver(
      account: account,
      category: category,
      sortType: sortType,
      onlyCached: effectiveCached,
      searchText: searchText
    ) {
      fetchedController = preloaded.0
      usingPreloaded = true
      return
    }

    usingPreloaded = false
    let frc = SongsFetchedResultsController(
      coreDataCompanion: appDelegate.storage.main,
      account: account,
      sortType: sortType,
      isGroupedInAlphabeticSections: false
    )
    frc.fetchResultsController.fetchRequest.fetchBatchSize = 60
    fetchedController = frc
    localObserver.attach(to: frc, fetchImmediately: false)
    applySearch()
  }

  private func applySearch() {
    let effectiveCached = themeState.isOfflineMode || onlyCached
    if usingPreloaded {
      if !searchText.isEmpty || category != .all || effectiveCached != themeState.isOfflineMode {
        rebuildController()
        return
      }
    }
    fetchedController?.search(
      searchText: searchText,
      onlyCachedSongs: effectiveCached,
      displayFilter: category
    )
    if usingPreloaded {
      SongsLibraryPreloader.shared.observer.syncFromController()
    } else {
      localObserver.syncFromController()
    }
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
