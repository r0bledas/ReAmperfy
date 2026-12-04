//
//  SearchViewModel.swift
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
import Foundation
import Observation
import UIKit

@MainActor
@Observable
final class SearchViewModel {
  enum Scope: String, CaseIterable, Hashable {
    case all = "All"
    case artists = "Artists"
    case albums = "Albums"
    case playlists = "Playlists"
    case songs = "Songs"
  }

  private nonisolated static let categoryItemLimit = 20

  var query = ""
  var scope: Scope = .all
  var onlyDownloaded = false
  private(set) var isSearchingLocal = false
  private(set) var isSearchingRemote = false

  private(set) var history: [SearchHistoryItem] = []
  private(set) var artists: [Artist] = []
  private(set) var albums: [Album] = []
  private(set) var playlists: [Playlist] = []
  private(set) var songs: [Song] = []

  private let account: Account
  private let accountObjectId: NSManagedObjectID
  private var debounceTask: Task<(), Never>?
  private var remoteTask: Task<(), Never>?

  private var appDelegate: AppDelegate {
    UIApplication.shared.delegate as! AppDelegate
  }

  init(account: Account) {
    self.account = account
    self.accountObjectId = account.managedObject.objectID
    self.history = (UIApplication.shared.delegate as! AppDelegate)
      .storage.main.library.getSearchHistory(for: account)
  }

  var isQueryEmpty: Bool {
    query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
  }

  var hasResults: Bool {
    switch scope {
    case .all:
      return !artists.isEmpty || !albums.isEmpty || !playlists.isEmpty || !songs.isEmpty
    case .artists:
      return !artists.isEmpty
    case .albums:
      return !albums.isEmpty
    case .playlists:
      return !playlists.isEmpty
    case .songs:
      return !songs.isEmpty
    }
  }

  func scheduleSearch() {
    debounceTask?.cancel()
    remoteTask?.cancel()

    let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
    if trimmed.isEmpty {
      isSearchingLocal = false
      isSearchingRemote = false
      artists = []
      albums = []
      playlists = []
      songs = []
      history = appDelegate.storage.main.library.getSearchHistory(for: account)
      return
    }

    let onlyCached = appDelegate.storage.settings.user.isOfflineMode
      || (AppThemeState.shared?.isShowDownloadedSearchScope == true && onlyDownloaded)
    isSearchingLocal = true

    debounceTask = Task { @MainActor [weak self] in
      try? await Task.sleep(for: .milliseconds(250))
      guard !Task.isCancelled, let self else { return }

      await self.runLocalFuzzySearch(searchText: trimmed, onlyCached: onlyCached)
      self.isSearchingLocal = false

      if !onlyCached, self.appDelegate.storage.settings.user.isOnlineMode {
        self.runRemoteSearch(searchText: trimmed)
      }
    }
  }

  func recordHistory(for container: PlayableContainable) {
    _ = appDelegate.storage.main.library.createOrUpdateSearchHistory(container: container)
    appDelegate.storage.main.library.saveContext()
    history = appDelegate.storage.main.library.getSearchHistory(for: account)
  }

  func clearHistory() {
    appDelegate.storage.main.library.deleteSearchHistory()
    appDelegate.storage.main.library.saveContext()
    history = []
  }

  private struct SearchResultIDs: Sendable {
    var artistIDs: [NSManagedObjectID] = []
    var albumIDs: [NSManagedObjectID] = []
    var playlistIDs: [NSManagedObjectID] = []
    var songIDs: [NSManagedObjectID] = []
  }

  private func runLocalFuzzySearch(searchText: String, onlyCached: Bool) async {
    let accountID = accountObjectId
    let storage = appDelegate.storage
    do {
      let resultIDs = try await storage.async.performAndGet { asyncCompanion in
        let accountAsync = asyncCompanion.library.getAccount(managedObjectId: accountID)
        let artists = asyncCompanion.library.searchArtists(
          for: accountAsync,
          searchText: searchText,
          onlyCached: onlyCached,
          displayFilter: .all
        )
        let albums = asyncCompanion.library.searchAlbums(
          for: accountAsync,
          searchText: searchText,
          onlyCached: onlyCached,
          displayFilter: .all
        )
        let playlists = asyncCompanion.library.searchPlaylists(
          for: accountAsync,
          searchText: searchText,
          playlistSearchCategory: onlyCached ? .cached : .all
        )
        let songs = asyncCompanion.library.searchSongs(
          for: accountAsync,
          searchText: searchText,
          onlyCached: onlyCached,
          displayFilter: .all
        )

        var ids = SearchResultIDs()
        ids.artistIDs = FuzzySearcher
          .findBestMatch(in: artists, search: searchText, isTokenized: true)
          .prefix(upToAsArray: Self.categoryItemLimit)
          .compactMap { ($0 as? Artist)?.managedObject.objectID }
        ids.albumIDs = FuzzySearcher
          .findBestMatch(in: albums, search: searchText, isTokenized: true)
          .prefix(upToAsArray: Self.categoryItemLimit)
          .compactMap { ($0 as? Album)?.managedObject.objectID }
        ids.playlistIDs = FuzzySearcher
          .findBestMatch(in: playlists, search: searchText, isTokenized: true)
          .prefix(upToAsArray: Self.categoryItemLimit)
          .compactMap { ($0 as? Playlist)?.managedObject.objectID }
        ids.songIDs = FuzzySearcher.findBestMatch(
          in: songs,
          search: searchText,
          isTokenized: true,
          searchableText: { "\($0.name) \(($0 as? Song)?.creatorName ?? "")" }
        )
        .prefix(upToAsArray: Self.categoryItemLimit)
        .compactMap { ($0 as? Song)?.managedObject.objectID }
        return ids
      }

      guard !Task.isCancelled,
            searchText == query.trimmingCharacters(in: .whitespacesAndNewlines)
      else { return }

      let mainContext = storage.main.context
      artists = resultIDs.artistIDs
        .compactMap { (try? mainContext.existingObject(with: $0)) as? ArtistMO }
        .map { Artist(managedObject: $0) }
      albums = resultIDs.albumIDs
        .compactMap { (try? mainContext.existingObject(with: $0)) as? AlbumMO }
        .map { Album(managedObject: $0) }
      playlists = resultIDs.playlistIDs
        .compactMap { (try? mainContext.existingObject(with: $0)) as? PlaylistMO }
        .map { Playlist(library: storage.main.library, managedObject: $0) }
      songs = resultIDs.songIDs
        .compactMap { (try? mainContext.existingObject(with: $0)) as? SongMO }
        .map { Song(managedObject: $0) }
    } catch {
      // Ignore background cancellation
    }
  }

  private func runRemoteSearch(searchText: String) {
    remoteTask?.cancel()
    remoteTask = Task { @MainActor [weak self] in
      guard let self else { return }
      isSearchingRemote = true
      defer { isSearchingRemote = false }

      let accountInfo = account.info
      let tasks: [Task<(), Never>] = [
        Task { @MainActor [weak self] in
          guard let self else { return }
          do {
            try await self.appDelegate.getMeta(accountInfo).librarySyncer
              .searchArtists(searchText: searchText)
          } catch {
            self.appDelegate.eventLogger.report(topic: "Artists Search", error: error, displayPopup: false)
          }
        },
        Task { @MainActor [weak self] in
          guard let self else { return }
          do {
            try await self.appDelegate.getMeta(accountInfo).librarySyncer
              .searchAlbums(searchText: searchText)
          } catch {
            self.appDelegate.eventLogger.report(topic: "Albums Search", error: error, displayPopup: false)
          }
        },
        Task { @MainActor [weak self] in
          guard let self else { return }
          do {
            try await self.appDelegate.getMeta(accountInfo).librarySyncer
              .searchSongs(searchText: searchText)
          } catch {
            self.appDelegate.eventLogger.report(topic: "Songs Search", error: error, displayPopup: false)
          }
        },
      ]
      for task in tasks {
        await task.value
      }

      guard !Task.isCancelled else { return }
      let onlyCached = appDelegate.storage.settings.user.isOfflineMode
      || (AppThemeState.shared?.isShowDownloadedSearchScope == true && onlyDownloaded)
      await runLocalFuzzySearch(searchText: searchText, onlyCached: onlyCached)
    }
  }
}
