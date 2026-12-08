//
//  ArtistsView.swift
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

struct ArtistsView: View {
  let account: Account
  let initialFilter: ArtistCategoryFilter

  @Environment(AppCoordinator.self)
  private var coordinator
  @Environment(AppThemeState.self)
  private var themeState

  @State
  private var observer = FetchedResultsObserver<ArtistMO>()
  @State
  private var fetchedController: ArtistFetchedResultsController?
  @State
  private var searchText = ""
  @State
  private var onlyCached = false
  @State
  private var sortType: ArtistElementSortType = .defaultValue
  @State
  private var filter: ArtistCategoryFilter = .albumArtists

  var body: some View {
    Group {
      let artists = observer.objects.map { Artist(managedObject: $0) }
      if artists.isEmpty {
        ContentUnavailableView {
          Label("No Artists", systemImage: "music.mic")
        } description: {
          Text(searchText.isEmpty ? "No artists match the current filter." : "No artists match \"\(searchText)\".")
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
          if sortType == .name, searchText.isEmpty, !observer.sections.isEmpty {
            ForEach(observer.sections) { section in
              Section(section.title) {
                ForEach(section.objects.map { Artist(managedObject: $0) }, id: \.managedObject.objectID) { artist in
                  ArtistRowView(artist: artist)
                    .onTapGesture {
                      coordinator.navigate(to: .artist(artist.managedObject.objectID))
                    }
                }
              }
            }
          } else {
            ForEach(artists, id: \.managedObject.objectID) { artist in
              ArtistRowView(artist: artist)
                .onTapGesture {
                  coordinator.navigate(to: .artist(artist.managedObject.objectID))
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
    .navigationTitle(initialFilter == .favorites ? "Favorite Artists" : "Artists")
    .alwaysVisibleSearchable(text: $searchText, prompt: "Search...")
    .toolbar {
      ToolbarItem(placement: .topBarTrailing) {
        Menu {
          if initialFilter != .favorites {
            Picker("Show", selection: $filter) {
              Text("Album Artists").tag(ArtistCategoryFilter.albumArtists)
              Text("All Artists").tag(ArtistCategoryFilter.all)
              Text("Favorites").tag(ArtistCategoryFilter.favorites)
            }
          }

          Picker("Sort By", selection: $sortType) {
            Text("Name").tag(ArtistElementSortType.name)
            Text("Newest").tag(ArtistElementSortType.newest)
            Text("Rating").tag(ArtistElementSortType.rating)
            Text("Duration").tag(ArtistElementSortType.duration)
          }

          if !themeState.isOfflineMode {
            Toggle(isOn: $onlyCached) {
              Label("Downloaded Only", systemImage: "arrow.down.circle")
            }
          }
        } label: {
          Image(systemName: "arrow.up.arrow.down")
        }
      }
    }
    .task {
      if fetchedController == nil {
        await Task.yield()
        filter = initialFilter == .favorites ? .favorites : appDelegate.storage.settings.user.artistsFilterSetting
        sortType = appDelegate.storage.settings.user.artistsSortSetting
        onlyCached = themeState.isOfflineMode
        rebuildController()
      }
      if filter == .favorites {
        await syncFromRemote(force: false)
      }
    }
    .onChange(of: searchText) { _, _ in applySearch() }
    .onChange(of: onlyCached) { _, _ in applySearch() }
    .onChange(of: themeState.isOfflineMode) { _, newValue in
      onlyCached = newValue
      applySearch()
    }
    .onChange(of: filter) { _, newValue in
      if initialFilter != .favorites {
        appDelegate.storage.settings.user.artistsFilterSetting = newValue
      }
      applySearch()
    }
    .onChange(of: sortType) { _, newValue in
      appDelegate.storage.settings.user.artistsSortSetting = newValue
      rebuildController()
    }
  }

  private func rebuildController() {
    let frc = ArtistFetchedResultsController(
      coreDataCompanion: appDelegate.storage.main,
      account: account,
      sortType: sortType,
      isGroupedInAlphabeticSections: sortType == .name
    )
    frc.fetchResultsController.fetchRequest.fetchBatchSize = 60
    fetchedController = frc
    observer.attach(to: frc, fetchImmediately: false)
    applySearch()
  }

  private func applySearch() {
    let effectiveCached = themeState.isOfflineMode || onlyCached
    fetchedController?.search(
      searchText: searchText,
      onlyCached: effectiveCached,
      displayFilter: filter
    )
    observer.syncFromController()
  }

  private func syncFromRemote(force: Bool) async {
    guard appDelegate.storage.settings.user.isOnlineMode else { return }
    let key = "artists-\(filter)-\(account.info.ident)"
    await RefreshCoordinator.shared.refreshIfNeeded(key: key, cooldown: 90, force: force) {
      let meta = appDelegate.getMeta(account.info)
      do {
        if filter == .favorites {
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
        appDelegate.eventLogger.report(topic: "Artists Sync", error: error, displayPopup: false)
      }
    }
  }
}
