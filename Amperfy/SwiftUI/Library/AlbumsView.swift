//
//  AlbumsView.swift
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

struct AlbumsView: View {
  let account: Account
  let category: DisplayCategoryFilter

  @Environment(AppCoordinator.self)
  private var coordinator
  @Environment(AppThemeState.self)
  private var themeState

  @State
  private var observer = FetchedResultsObserver<AlbumMO>()
  @State
  private var fetchedController: AlbumFetchedResultsController?
  @State
  private var searchText = ""
  @State
  private var onlyCached = false
  @State
  private var sortType: AlbumElementSortType = .defaultValue
  @State
  private var displayStyle: AlbumsDisplayStyle = .grid
  @State
  private var gridColumnsCount = 2
  @State
  private var currentOffset = 50
  @State
  private var isLoadingMore = false
  @State
  private var hasMorePages = true

  private var supportsPagination: Bool {
    (category == .newest || category == .recent) && !themeState.isOfflineMode && searchText.isEmpty
  }

  private var titleText: String {
    switch category {
    case .all: "Albums"
    case .favorites: "Favorite Albums"
    case .newest: "Newest Albums"
    case .recent: "Recently Played"
    }
  }

  private var defaultSort: AlbumElementSortType {
    switch category {
    case .newest: .newest
    case .recent: .recent
    default: appDelegate.storage.settings.user.albumsSortSetting
    }
  }

  var body: some View {
    Group {
      let albums = observer.objects.map { Album(managedObject: $0) }
      if albums.isEmpty {
        ContentUnavailableView {
          Label("No Albums", systemImage: "square.stack")
        } description: {
          Text(searchText.isEmpty ? "No albums match the current filter." : "No albums match \"\(searchText)\".")
        } actions: {
          if searchText.isEmpty, !themeState.isOfflineMode {
            Button("Refresh") {
              Task { await syncFromRemote(force: true) }
            }
            .buttonStyle(.bordered)
          }
        }
      } else if displayStyle == .grid {
        ScrollView {
          let columns = Array(
            repeating: GridItem(.flexible(), spacing: 14),
            count: max(2, gridColumnsCount)
          )
          LazyVGrid(columns: columns, spacing: 18) {
            ForEach(albums, id: \.managedObject.objectID) { album in
              MediaCardView(container: album)
                .onTapGesture {
                  coordinator.navigate(to: .album(album.managedObject.objectID))
                }
            }
          }
          .padding(.horizontal, 16)
          .padding(.vertical, 12)

          if supportsPagination, hasMorePages {
            Button {
              Task { await loadMore() }
            } label: {
              if isLoadingMore {
                ProgressView()
                  .frame(maxWidth: .infinity)
                  .padding(.vertical, 12)
              } else {
                Text("Load More Albums")
                  .font(.subheadline.weight(.semibold))
                  .frame(maxWidth: .infinity)
                  .padding(.vertical, 12)
              }
            }
            .buttonStyle(.bordered)
            .disabled(isLoadingMore)
            .padding(.horizontal, 16)
            .padding(.bottom, 16)
          }
        }
        .refreshable {
          await syncFromRemote(force: true)
        }
      } else {
        List {
          if sortType == .name, searchText.isEmpty, !observer.sections.isEmpty {
            ForEach(observer.sections) { section in
              Section(section.title) {
                ForEach(section.objects.map { Album(managedObject: $0) }, id: \.managedObject.objectID) { album in
                  AlbumRowView(album: album)
                    .onTapGesture {
                      coordinator.navigate(to: .album(album.managedObject.objectID))
                    }
                }
              }
            }
          } else {
            ForEach(albums, id: \.managedObject.objectID) { album in
              AlbumRowView(album: album)
                .onTapGesture {
                  coordinator.navigate(to: .album(album.managedObject.objectID))
                }
            }
          }

          if supportsPagination, hasMorePages {
            Section {
              Button {
                Task { await loadMore() }
              } label: {
                HStack {
                  Spacer()
                  if isLoadingMore {
                    ProgressView()
                  } else {
                    Text("Load More Albums")
                      .font(.subheadline.weight(.semibold))
                  }
                  Spacer()
                }
              }
              .disabled(isLoadingMore)
            }
          }
        }
        .listStyle(.plain)
        .refreshable {
          await syncFromRemote(force: true)
        }
      }
    }
    .navigationTitle(titleText)
    .alwaysVisibleSearchable(text: $searchText, prompt: "Search...")
    .toolbar {
      ToolbarItem(placement: .topBarTrailing) {
        Menu {
          Picker("View", selection: $displayStyle) {
            Label("Grid", systemImage: "square.grid.2x2").tag(AlbumsDisplayStyle.grid)
            Label("List", systemImage: "list.bullet").tag(AlbumsDisplayStyle.table)
          }

          if displayStyle == .grid {
            Picker("Grid Columns", selection: $gridColumnsCount) {
              Text("2 Columns").tag(2)
              Text("3 Columns").tag(3)
              Text("4 Columns").tag(4)
            }
          }

          if category == .all || category == .favorites {
            Picker("Sort By", selection: $sortType) {
              Text("Name").tag(AlbumElementSortType.name)
              Text("Artist").tag(AlbumElementSortType.artist)
              Text("Newest").tag(AlbumElementSortType.newest)
              Text("Year").tag(AlbumElementSortType.year)
              Text("Rating").tag(AlbumElementSortType.rating)
              Text("Duration").tag(AlbumElementSortType.duration)
            }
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
        sortType = defaultSort
        displayStyle = appDelegate.storage.settings.user.albumsStyleSetting
        gridColumnsCount = max(2, min(4, appDelegate.storage.settings.user.albumsGridSizeSetting))
        onlyCached = themeState.isOfflineMode
        rebuildController()
      }
      await syncFromRemote(force: false)
    }
    .onChange(of: searchText) { _, _ in applySearch() }
    .onChange(of: onlyCached) { _, _ in applySearch() }
    .onChange(of: themeState.isOfflineMode) { _, newValue in
      onlyCached = newValue
      applySearch()
    }
    .onChange(of: sortType) { _, newValue in
      if category == .all || category == .favorites {
        appDelegate.storage.settings.user.albumsSortSetting = newValue
      }
      rebuildController()
    }
    .onChange(of: displayStyle) { _, newValue in
      appDelegate.storage.settings.user.albumsStyleSetting = newValue
    }
    .onChange(of: gridColumnsCount) { _, newValue in
      appDelegate.storage.settings.user.albumsGridSizeSetting = newValue
    }
  }

  private func rebuildController() {
    let frc = AlbumFetchedResultsController(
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
      displayFilter: category
    )
    observer.syncFromController()
  }

  private func syncFromRemote(force: Bool) async {
    guard appDelegate.storage.settings.user.isOnlineMode else { return }
    let key = "albums-\(category)-\(account.info.ident)"
    await RefreshCoordinator.shared.refreshIfNeeded(key: key, cooldown: 90, force: force) {
      let meta = appDelegate.getMeta(account.info)
      do {
        switch category {
        case .newest:
          try await AutoDownloadLibrarySyncer(
            storage: appDelegate.storage,
            account: account,
            librarySyncer: meta.librarySyncer,
            playableDownloadManager: meta.playableDownloadManager
          ).syncNewestLibraryElements(offset: 0, count: 50)
          currentOffset = 50
          hasMorePages = true
        case .recent:
          try await meta.librarySyncer.syncRecentAlbums(offset: 0, count: 50)
          currentOffset = 50
          hasMorePages = true
        case .favorites:
          try await meta.librarySyncer.syncFavoriteLibraryElements()
        case .all:
          break
        }
      } catch {
        appDelegate.eventLogger.report(topic: "Albums Sync", error: error, displayPopup: false)
      }
    }
  }

  private func loadMore() async {
    guard !isLoadingMore, supportsPagination else { return }
    isLoadingMore = true
    defer { isLoadingMore = false }
    let previousCount = observer.objects.count
    let meta = appDelegate.getMeta(account.info)
    do {
      switch category {
      case .newest:
        try await AutoDownloadLibrarySyncer(
          storage: appDelegate.storage,
          account: account,
          librarySyncer: meta.librarySyncer,
          playableDownloadManager: meta.playableDownloadManager
        ).syncNewestLibraryElements(offset: currentOffset, count: 50)
      case .recent:
        try await meta.librarySyncer.syncRecentAlbums(offset: currentOffset, count: 50)
      default:
        return
      }
      currentOffset += 50
      observer.syncFromController()
      if observer.objects.count <= previousCount {
        hasMorePages = false
      }
    } catch {
      appDelegate.eventLogger.report(topic: "Albums Load More", error: error, displayPopup: false)
    }
  }
}
