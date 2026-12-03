//
//  HomeManager.swift
//  Amperfy
//
//  Created by Maximilian Bauer on 29.12.25.
//  Copyright (c) 2025 Maximilian Bauer. All rights reserved.
//
//  This program is free software: you can redistribute it and/or modify
//  it under the terms of the GNU General Public License as published by
//  the Free Software Foundation, either version 3 of the License, or
//  (at your option) any later version.
//
//  This program is distributed in the hope that it will be useful,
//  but WITHOUT ANY WARRANTY; without even the implied warranty of
//  MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
//  GNU General Public License for more details.
//
//  You should have received a copy of the GNU General Public License
//  along with this program.  If not, see <http://www.gnu.org/licenses/>.
//

import AmperfyKit
import CoreData
import OSLog
import UIKit

// MARK: - HomeItem

struct HomeItem: Identifiable, Hashable, @unchecked Sendable {
  let id: String
  var playableContainable: PlayableContainable
  let artworkFingerprint: [NSManagedObjectID]

  init(section: HomeSection, playableContainable: PlayableContainable) {
    if let playlist = playableContainable as? Playlist {
      self.artworkFingerprint = playlist.managedObject.artworkItems.map(\.objectID)
    } else {
      self.artworkFingerprint = []
    }
    let identifier = playableContainable.containerIdentifier
    self.id =
      "\(section)|\(identifier.type.map { "\($0)" } ?? "")|\(identifier.objectID ?? playableContainable.id)"
    self.playableContainable = playableContainable
  }

  static func == (lhs: HomeItem, rhs: HomeItem) -> Bool {
    lhs.id == rhs.id
  }

  func hash(into hasher: inout Hasher) {
    hasher.combine(id)
  }
}

// MARK: - HomeFRCDelegateBridge

@MainActor
private final class HomeFRCDelegateBridge: NSObject, @preconcurrency NSFetchedResultsControllerDelegate {
  var onDidChange: (@MainActor (NSFetchedResultsController<NSFetchRequestResult>) -> ())?

  func controllerDidChangeContent(_ controller: NSFetchedResultsController<NSFetchRequestResult>) {
    MainActor.assumeIsolated {
      onDidChange?(controller)
    }
  }
}

// MARK: - HomeManager

@MainActor
class HomeManager: NSObject {
  public static let sectionMaxItemCount = 20

  public var orderedVisibleSections: [HomeSection]
  public var data: [HomeSection: [HomeItem]] = [:]
  public var applySnapshotCB: VoidFunctionCallback?

  private let account: Account
  private let storage: PersistentStorage
  private let getMeta: (_ accountInfo: AccountInfo) -> MetaManager
  private let eventLogger: EventLogger
  private let frcDelegateBridge = HomeFRCDelegateBridge()

  var isOfflineMode: Bool {
    storage.settings.user.isOfflineMode
  }

  private var albumsRecentlyPlayedFetchController: AlbumFetchedResultsController?
  private var albumsNewestFetchController: AlbumFetchedResultsController?
  private var playlistsLastTimePlayedFetchController: PlaylistFetchedResultsController?
  private var podcastEpisodesFetchedController: PodcastEpisodesReleaseDateFetchedResultsController?
  private var podcastsFetchedController: PodcastFetchedResultsController?
  private var radiosFetchedController: RadiosFetchedResultsController?

  init(
    account: Account,
    storage: PersistentStorage,
    getMeta: @escaping (_ accountInfo: AccountInfo) -> MetaManager,
    eventLogger: EventLogger
  ) {
    self.account = account
    self.storage = storage
    self.getMeta = getMeta
    self.eventLogger = eventLogger
    self.orderedVisibleSections = storage.settings.accounts
      .getSetting(account.info).read.homeSections
    super.init()
    self.frcDelegateBridge.onDidChange = { [weak self] controller in
      self?.handleControllerDidChange(controller)
    }
  }

  func createFetchController() {
    if orderedVisibleSections.contains(where: { $0 == .recentlyPlayedAlbums }) {
      albumsRecentlyPlayedFetchController = AlbumFetchedResultsController(
        coreDataCompanion: storage.main, account: account,
        sortType: .recent,
        isGroupedInAlphabeticSections: false,
        fetchLimit: Self.sectionMaxItemCount
      )
      albumsRecentlyPlayedFetchController?.delegate = frcDelegateBridge
      albumsRecentlyPlayedFetchController?.search(
        searchText: "",
        onlyCached: isOfflineMode,
        displayFilter: .recent
      )
      updateAlbumsRecentlyPlayed()
    } else {
      albumsRecentlyPlayedFetchController?.delegate = nil
      albumsRecentlyPlayedFetchController = nil
    }

    if orderedVisibleSections.contains(where: { $0 == .newestAlbums }) {
      albumsNewestFetchController = AlbumFetchedResultsController(
        coreDataCompanion: storage.main, account: account,
        sortType: .newest,
        isGroupedInAlphabeticSections: false,
        fetchLimit: Self.sectionMaxItemCount
      )
      albumsNewestFetchController?.delegate = frcDelegateBridge
      albumsNewestFetchController?.search(
        searchText: "",
        onlyCached: isOfflineMode,
        displayFilter: .newest
      )
      updateAlbumsNewest()
    } else {
      albumsNewestFetchController?.delegate = nil
      albumsNewestFetchController = nil
    }

    if orderedVisibleSections.contains(where: { $0 == .randomAlbums }) {
      Task { @MainActor in
        await updateRandomAlbums(isOfflineMode: isOfflineMode)
      }
    }
    if orderedVisibleSections.contains(where: { $0 == .randomArtists }) {
      Task { @MainActor in
        await updateRandomArtists(isOfflineMode: isOfflineMode)
      }
    }
    if orderedVisibleSections.contains(where: { $0 == .randomGenres }) {
      Task { @MainActor in
        await updateRandomGenres()
      }
    }
    if orderedVisibleSections.contains(where: { $0 == .randomSongs }) {
      Task { @MainActor in
        await updateRandomSongs(isOfflineMode: isOfflineMode)
      }
    }

    if orderedVisibleSections.contains(where: { $0 == .lastTimePlayedPlaylists }) {
      playlistsLastTimePlayedFetchController = PlaylistFetchedResultsController(
        coreDataCompanion: storage.main, account: account,
        sortType: .lastPlayed,
        isGroupedInAlphabeticSections: false,
        fetchLimit: Self.sectionMaxItemCount
      )
      playlistsLastTimePlayedFetchController?.delegate = frcDelegateBridge
      playlistsLastTimePlayedFetchController?.search(
        searchText: "",
        playlistSearchCategory: isOfflineMode ? .cached : .all
      )
      updatePlaylistsLastTimePlayed()
    } else {
      playlistsLastTimePlayedFetchController?.delegate = nil
      playlistsLastTimePlayedFetchController = nil
    }

    if orderedVisibleSections.contains(where: { $0 == .newestPodcastEpisodes }) {
      podcastEpisodesFetchedController = PodcastEpisodesReleaseDateFetchedResultsController(
        coreDataCompanion: storage.main, account: account,
        isGroupedInAlphabeticSections: false,
        fetchLimit: Self.sectionMaxItemCount
      )
      podcastEpisodesFetchedController?.delegate = frcDelegateBridge
      podcastEpisodesFetchedController?.search(searchText: "", onlyCachedSongs: isOfflineMode)
      updatePodcastEpisodesNewest()
    } else {
      podcastEpisodesFetchedController?.delegate = nil
      podcastEpisodesFetchedController = nil
    }

    if orderedVisibleSections.contains(where: { $0 == .podcasts }) {
      podcastsFetchedController = PodcastFetchedResultsController(
        coreDataCompanion: storage.main, account: account,
        isGroupedInAlphabeticSections: false
      )
      podcastsFetchedController?.delegate = frcDelegateBridge
      podcastsFetchedController?.search(searchText: "", onlyCached: isOfflineMode)
      updatePodcasts()
    } else {
      podcastsFetchedController?.delegate = nil
      podcastsFetchedController = nil
    }

    if orderedVisibleSections.contains(where: { $0 == .radios }), !isOfflineMode {
      radiosFetchedController = RadiosFetchedResultsController(
        coreDataCompanion: storage.main, account: account,
        isGroupedInAlphabeticSections: true
      )
      radiosFetchedController?.delegate = frcDelegateBridge
      radiosFetchedController?.fetch()
      updateRadios()
    } else {
      radiosFetchedController?.delegate = nil
      radiosFetchedController = nil
      data[.radios] = nil
    }
  }

  /// Preserves exact CarPlay signature while delegating to throttled `refreshFromRemote(force: false)`.
  func updateFromRemote() {
    Task { @MainActor in
      await refreshFromRemote(force: false)
    }
  }

  /// Throttled remote sync with `displayPopup: false` so background refreshes never spam UI popups.
  func refreshFromRemote(force: Bool) async {
    guard storage.settings.user.isOnlineMode else { return }
    let key = "home-\(account.info.ident)"
    await RefreshCoordinator.shared.refreshIfNeeded(key: key, cooldown: 90, force: force) { [weak self] in
      guard let self else { return }
      var tasks: [Task<(), Never>] = []
      if self.orderedVisibleSections.contains(where: { $0 == .newestAlbums }) {
        tasks.append(Task { @MainActor [weak self] in
          guard let self else { return }
          do {
            try await AutoDownloadLibrarySyncer(
              storage: self.storage,
              account: self.account,
              librarySyncer: self.getMeta(self.account.info).librarySyncer,
              playableDownloadManager: self.getMeta(self.account.info).playableDownloadManager
            )
            .syncNewestLibraryElements(offset: 0, count: Self.sectionMaxItemCount)
          } catch {
            self.eventLogger.report(topic: "Newest Albums Sync", error: error, displayPopup: false)
          }
        })
      }
      if self.orderedVisibleSections.contains(where: { $0 == .recentlyPlayedAlbums }) {
        tasks.append(Task { @MainActor [weak self] in
          guard let self else { return }
          do {
            try await self.getMeta(self.account.info).librarySyncer
              .syncRecentAlbums(offset: 0, count: Self.sectionMaxItemCount)
          } catch {
            self.eventLogger.report(topic: "Recent Albums Sync", error: error, displayPopup: false)
          }
        })
      }
      if self.orderedVisibleSections.contains(where: { $0 == .lastTimePlayedPlaylists }) {
        tasks.append(Task { @MainActor [weak self] in
          guard let self else { return }
          do {
            try await self.getMeta(self.account.info).librarySyncer
              .syncDownPlaylistsWithoutSongs()
          } catch {
            self.eventLogger.report(topic: "Playlists Sync", error: error, displayPopup: false)
          }
        })
      }
      if self.orderedVisibleSections.contains(where: { $0 == .newestPodcastEpisodes }) {
        tasks.append(Task { @MainActor [weak self] in
          guard let self else { return }
          do {
            _ = try await AutoDownloadLibrarySyncer(
              storage: self.storage,
              account: self.account,
              librarySyncer: self.getMeta(self.account.info).librarySyncer,
              playableDownloadManager: self.getMeta(self.account.info).playableDownloadManager
            )
            .syncNewestPodcastEpisodes()
          } catch {
            self.eventLogger.report(topic: "Podcasts Sync", error: error, displayPopup: false)
          }
        })
      }
      if self.orderedVisibleSections.contains(where: { $0 == .radios }) {
        tasks.append(Task { @MainActor [weak self] in
          guard let self else { return }
          do {
            try await self.getMeta(self.account.info).librarySyncer.syncRadios()
          } catch {
            self.eventLogger.report(topic: "Radios Sync", error: error, displayPopup: false)
          }
        })
      }
      for task in tasks {
        await task.value
      }
    }
  }

  func updateAlbumsRecentlyPlayed() {
    if let albums = albumsRecentlyPlayedFetchController?.fetchedObjects {
      data[.recentlyPlayedAlbums] = albums.prefix(Self.sectionMaxItemCount)
        .map { Album(managedObject: $0) }
        .map { HomeItem(section: .recentlyPlayedAlbums, playableContainable: $0) }
      applySnapshotCB?()
    }
  }

  func updateAlbumsNewest() {
    if let albums = albumsNewestFetchController?.fetchedObjects {
      data[.newestAlbums] = albums.prefix(Self.sectionMaxItemCount)
        .map { Album(managedObject: $0) }
        .map { HomeItem(section: .newestAlbums, playableContainable: $0) }
      applySnapshotCB?()
    }
  }

  func updateRandomAlbums(isOfflineMode: Bool) async {
    let randomAlbums = storage.main.library.getRandomAlbums(
      for: account,
      count: Self.sectionMaxItemCount,
      onlyCached: isOfflineMode
    )
    data[.randomAlbums] = randomAlbums.map {
      HomeItem(section: .randomAlbums, playableContainable: $0)
    }
    applySnapshotCB?()
  }

  func updateRandomArtists(isOfflineMode: Bool) async {
    let randomArtists = storage.main.library.getRandomArtists(
      for: account,
      count: Self.sectionMaxItemCount,
      onlyCached: isOfflineMode
    )
    data[.randomArtists] = randomArtists.map {
      HomeItem(section: .randomArtists, playableContainable: $0)
    }
    applySnapshotCB?()
  }

  func updateRandomGenres() async {
    let randomGenres = storage.main.library.getRandomGenres(
      for: account,
      count: Self.sectionMaxItemCount
    )
    data[.randomGenres] = randomGenres.map {
      HomeItem(section: .randomGenres, playableContainable: $0)
    }
    applySnapshotCB?()
  }

  func updateRandomSongs(isOfflineMode: Bool) async {
    let randomSongs = storage.main.library.getRandomSongs(
      for: account,
      count: Self.sectionMaxItemCount,
      onlyCached: isOfflineMode
    )
    data[.randomSongs] = randomSongs.map {
      HomeItem(section: .randomSongs, playableContainable: $0)
    }
    applySnapshotCB?()
  }

  func updatePlaylistsLastTimePlayed() {
    if let playlists = playlistsLastTimePlayedFetchController?.fetchedObjects {
      data[.lastTimePlayedPlaylists] = playlists.prefix(Self.sectionMaxItemCount)
        .map { Playlist(library: storage.main.library, managedObject: $0) }
        .map { HomeItem(section: .lastTimePlayedPlaylists, playableContainable: $0) }
      applySnapshotCB?()
    }
  }

  func updatePodcastEpisodesNewest() {
    if let podcastEpisodes = podcastEpisodesFetchedController?.fetchedObjects {
      data[.newestPodcastEpisodes] = podcastEpisodes.prefix(Self.sectionMaxItemCount)
        .map { PodcastEpisode(managedObject: $0) }
        .map { HomeItem(section: .newestPodcastEpisodes, playableContainable: $0) }
      applySnapshotCB?()
    }
  }

  func updatePodcasts() {
    if let podcasts = podcastsFetchedController?.fetchedObjects {
      data[.podcasts] = podcasts.prefix(Self.sectionMaxItemCount)
        .map { Podcast(managedObject: $0) }
        .map { HomeItem(section: .podcasts, playableContainable: $0) }
      applySnapshotCB?()
    }
  }

  func updateRadios() {
    if let radios = radiosFetchedController?.fetchedObjects {
      data[.radios] = radios.prefix(Self.sectionMaxItemCount)
        .map { Radio(managedObject: $0) }
        .map { HomeItem(section: .radios, playableContainable: $0) }
      applySnapshotCB?()
    }
  }
  private func handleControllerDidChange(
    _ controller: NSFetchedResultsController<NSFetchRequestResult>
  ) {
    if controller == albumsRecentlyPlayedFetchController?.fetchResultsController {
      updateAlbumsRecentlyPlayed()
    } else if controller == albumsNewestFetchController?.fetchResultsController {
      updateAlbumsNewest()
    } else if controller == playlistsLastTimePlayedFetchController?.fetchResultsController {
      updatePlaylistsLastTimePlayed()
    } else if controller == podcastEpisodesFetchedController?.fetchResultsController {
      updatePodcastEpisodesNewest()
    } else if controller == podcastsFetchedController?.fetchResultsController {
      updatePodcasts()
    } else if controller == radiosFetchedController?.fetchResultsController {
      updateRadios()
    }
  }
}
