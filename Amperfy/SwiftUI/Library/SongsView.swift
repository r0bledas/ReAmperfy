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

  /// Fast O(count) random sampling from the already-batched FRC without hydrating the entire SongMO table.
  func sampleRandomSongs(
    account: Account,
    excluding excludedSong: Song?,
    count: Int
  ) -> [Song] {
    prewarmIfNeeded(account: account)
    let allMOs = observer.objects
    guard !allMOs.isEmpty else { return [] }
    let isOffline = AmperKit.shared.storage.settings.user.isOfflineMode
    let target = max(count, 1)
    let total = allMOs.count

    var picked: [Song] = []
    picked.reserveCapacity(target)
    var visitedOffsets = Set<Int>()
    let maxAttempts = min(total, target * 5)

    for _ in 0..<maxAttempts where picked.count < target {
      let offset = Int.random(in: 0..<total)
      guard visitedOffsets.insert(offset).inserted else { continue }
      let song = Song(managedObject: allMOs[offset])
      if song != excludedSong, song.isAvailableToUser(), (!isOffline || song.isCached) {
        picked.append(song)
      }
    }
    return picked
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
  private var hasLoadedLocal = false
  @State
  private var visibleLimit = 60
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

  private var displayedSongMOs: ArraySlice<SongMO> {
    songMOs.prefix(visibleLimit)
  }

  var body: some View {
    Group {
      if !hasLoadedLocal && songMOs.isEmpty {
        List {
          Section {
            PlayShuffleActionBar(
              isPlayEnabled: false,
              isShuffleEnabled: false,
              onPlay: {},
              onShuffle: {}
            )
            .listRowSeparator(.hidden)
          }
          SkeletonBackboneRows(count: 10, showArtwork: true)
        }
        .listStyle(.plain)
      } else if songMOs.isEmpty {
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
        let visible = displayedSongMOs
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

          ForEach(Array(visible.enumerated()), id: \.element.objectID) { idx, songMO in
            let song = Song(managedObject: songMO)
            SongRowView(
              song: song,
              showTrackNumber: false,
              showArtwork: true,
              onTap: {
                playSong(at: idx, songMO: songMO)
              }
            )
            .onAppear {
              if visibleLimit < songMOs.count, idx == visible.count - 1 {
                visibleLimit = min(visibleLimit + 180, songMOs.count)
              }
            }
          }
        }
        .listStyle(.plain)
        .refreshable {
          await syncFromRemote(force: true)
        }
      }
    }
    .navigationTitle(category == .favorites ? "Favorite Songs" : "Songs")
    .alwaysVisibleSearchable(text: $searchText, prompt: "Search...")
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
          hasLoadedLocal = true
        }
      }
    }
    .task {
      if fetchedController == nil {
        await Task.yield()
        rebuildController()
        hasLoadedLocal = true
      }
      if category == .favorites {
        await syncFromRemote(force: false)
      }
    }
    .onChange(of: searchText) { _, _ in
      visibleLimit = 60
      applySearch()
    }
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
    let all = songMOs
    guard !all.isEmpty else { return }
    AppHaptics.tap()
    let contextName = category == .favorites ? "Favorite Songs" : "Songs"
    let initialBatchSize = 4
    let windowSize = 32

    if shuffled {
      var indices = Array(all.indices)
      indices.shuffle()
      let firstBatch = indices.prefix(initialBatchSize).map { Song(managedObject: all[$0]) }
      guard !firstBatch.isEmpty else { return }
      let remainingIndices = Array(indices.dropFirst(initialBatchSize))

      playerState.setDeferredQueueFiller(nil)
      playerState.playShuffled(context: PlayContext(name: contextName, playables: firstBatch))
      let activeSeed = playerState.currentlyPlaying?.asSong
      if !remainingIndices.isEmpty {
        Task { @MainActor in
          try? await Task.sleep(for: .milliseconds(350))
          guard playerState.currentlyPlaying?.asSong == activeSeed else { return }
          let nextChunk = remainingIndices.prefix(windowSize - initialBatchSize).map { Song(managedObject: all[$0]) }
          if !nextChunk.isEmpty {
            playerState.player.appendContextQueue(playables: nextChunk)
            playerState.scheduleQueueSync()
          }
          var cursor = windowSize - initialBatchSize
          if cursor < remainingIndices.count {
            playerState.setDeferredQueueFiller {
              guard cursor < remainingIndices.count else { return [] }
              let end = min(cursor + 24, remainingIndices.count)
              let slice = remainingIndices[cursor..<end].map { Song(managedObject: all[$0]) }
              cursor = end
              return slice
            }
          }
        }
      }
    } else {
      let firstEnd = min(initialBatchSize, all.count)
      let firstBatch = (0..<firstEnd).map { Song(managedObject: all[$0]) }
      guard let seedSong = firstBatch.first else { return }

      playerState.setDeferredQueueFiller(nil)
      playerState.play(context: PlayContext(name: contextName, playables: firstBatch))
      if firstEnd < all.count {
        Task { @MainActor in
          try? await Task.sleep(for: .milliseconds(350))
          guard playerState.currentlyPlaying?.asSong == seedSong else { return }
          let secondEnd = min(windowSize, all.count)
          let nextChunk = (firstEnd..<secondEnd).map { Song(managedObject: all[$0]) }
          if !nextChunk.isEmpty {
            playerState.player.appendContextQueue(playables: nextChunk)
            playerState.scheduleQueueSync()
          }
          var cursor = secondEnd
          if cursor < all.count {
            playerState.setDeferredQueueFiller {
              guard cursor < all.count else { return [] }
              let end = min(cursor + 24, all.count)
              let slice = (cursor..<end).map { Song(managedObject: all[$0]) }
              cursor = end
              return slice
            }
          }
        }
      }
    }
  }

  private func playSong(at index: Int, songMO: SongMO) {
    let list = songMOs
    let tappedSong = Song(managedObject: songMO)
    AppHaptics.tap()
    let resolvedIndex: Int
    if index < list.count, list[index].objectID == songMO.objectID {
      resolvedIndex = index
    } else if let found = list.firstIndex(where: { $0.objectID == songMO.objectID }) {
      resolvedIndex = found
    } else {
      EntityActionCoordinator.play(container: tappedSong, playerState: playerState)
      return
    }

    let contextName = category == .favorites ? "Favorite Songs" : "Songs"
    let endInitial = min(resolvedIndex + 4, list.count)
    let firstBatch = (resolvedIndex..<endInitial).map { Song(managedObject: list[$0]) }

    playerState.setDeferredQueueFiller(nil)
    playerState.play(context: PlayContext(name: contextName, index: 0, playables: firstBatch))

    if endInitial < list.count {
      Task { @MainActor in
        try? await Task.sleep(for: .milliseconds(350))
        guard playerState.currentlyPlaying?.asSong == tappedSong else { return }
        let secondEnd = min(endInitial + 28, list.count)
        let nextChunk = (endInitial..<secondEnd).map { Song(managedObject: list[$0]) }
        if !nextChunk.isEmpty {
          playerState.player.appendContextQueue(playables: nextChunk)
          playerState.scheduleQueueSync()
        }
        var cursor = secondEnd
        if cursor < list.count {
          playerState.setDeferredQueueFiller {
            guard cursor < list.count else { return [] }
            let end = min(cursor + 24, list.count)
            let slice = (cursor..<end).map { Song(managedObject: list[$0]) }
            cursor = end
            return slice
          }
        }
      }
    }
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
