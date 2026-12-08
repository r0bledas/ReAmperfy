//
//  PlaylistsView.swift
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

struct PlaylistsView: View {
  let account: Account

  @Environment(AppCoordinator.self)
  private var coordinator
  @Environment(AppThemeState.self)
  private var themeState

  @State
  private var observer = FetchedResultsObserver<PlaylistMO>()
  @State
  private var fetchedController: PlaylistFetchedResultsController?
  @State
  private var searchText = ""
  @State
  private var filterCategory: PlaylistSearchCategory = .all
  @State
  private var sortType: PlaylistSortType = .name
  @State
  private var isShowingNewPlaylistAlert = false
  @State
  private var newPlaylistName = ""
  @State
  private var playlistToDelete: Playlist?

  private var playlists: [Playlist] {
    observer.objects.map {
      Playlist(library: appDelegate.storage.main.library, managedObject: $0)
    }
  }

  var body: some View {
    Group {
      if playlists.isEmpty {
        ContentUnavailableView {
          Label("No Playlists", systemImage: "music.note.list")
        } description: {
          Text(searchText.isEmpty ? "Create a playlist or sync from your server." : "No playlists match \"\(searchText)\".")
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
          ForEach(playlists, id: \.managedObject.objectID) { playlist in
            let canDelete = !themeState.isOfflineMode && !playlist.isSmartPlaylist
            PlaylistRowView(playlist: playlist, allowsSwipeActions: !canDelete)
              .onTapGesture {
                coordinator.navigate(to: .playlist(playlist.managedObject.objectID))
              }
              .swipeActions(edge: .trailing) {
                if canDelete {
                  Button(role: .destructive) {
                    playlistToDelete = playlist
                  } label: {
                    Label("Delete", systemImage: "trash")
                  }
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
    .navigationTitle("Playlists")
    .alwaysVisibleSearchable(text: $searchText, prompt: "Search...")
    .toolbar {
      ToolbarItem(placement: .topBarTrailing) {
        HStack(spacing: 12) {
          if !themeState.isOfflineMode {
            Button {
              newPlaylistName = ""
              isShowingNewPlaylistAlert = true
            } label: {
              Image(systemName: "plus")
            }
            .accessibilityLabel("New Playlist")
          }

          Menu {
            Picker("Filter", selection: $filterCategory) {
              Text("All").tag(PlaylistSearchCategory.all)
              Text("User Playlists").tag(PlaylistSearchCategory.userOnly)
              Text("Smart Playlists").tag(PlaylistSearchCategory.smartOnly)
              Text("Downloaded").tag(PlaylistSearchCategory.cached)
            }

            Picker("Sort By", selection: $sortType) {
              Text("Name").tag(PlaylistSortType.name)
              Text("Last Played").tag(PlaylistSortType.lastPlayed)
              Text("Last Changed").tag(PlaylistSortType.lastChanged)
              Text("Duration").tag(PlaylistSortType.duration)
            }
          } label: {
            Image(systemName: "arrow.up.arrow.down")
          }
        }
      }
    }
    .alert("New Playlist", isPresented: $isShowingNewPlaylistAlert) {
      TextField("Playlist Name", text: $newPlaylistName)
      Button("Create") {
        let trimmed = newPlaylistName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        Task { await createPlaylist(name: trimmed) }
      }
      Button("Cancel", role: .cancel) {}
    }
    .alert(
      "Delete Playlist?",
      isPresented: Binding(
        get: { playlistToDelete != nil },
        set: { if !$0 { playlistToDelete = nil } }
      )
    ) {
      Button("Delete", role: .destructive) {
        if let target = playlistToDelete {
          Task { await deletePlaylist(target) }
        }
      }
      Button("Cancel", role: .cancel) {
        playlistToDelete = nil
      }
    } message: {
      if let target = playlistToDelete {
        Text("Are you sure you want to delete \"\(target.name)\" from your server?")
      }
    }
    .task {
      if fetchedController == nil {
        await Task.yield()
        sortType = appDelegate.storage.settings.user.playlistsSortSetting
        filterCategory = themeState.isOfflineMode ? .cached : .all
        rebuildController()
      }
      await syncFromRemote(force: false)
    }
    .onChange(of: searchText) { _, _ in applySearch() }
    .onChange(of: filterCategory) { _, _ in applySearch() }
    .onChange(of: themeState.isOfflineMode) { _, newValue in
      filterCategory = newValue ? .cached : .all
      applySearch()
    }
    .onChange(of: sortType) { _, newValue in
      appDelegate.storage.settings.user.playlistsSortSetting = newValue
      rebuildController()
    }
  }

  private func rebuildController() {
    let frc = PlaylistFetchedResultsController(
      coreDataCompanion: appDelegate.storage.main,
      account: account,
      sortType: sortType,
      isGroupedInAlphabeticSections: false
    )
    frc.fetchResultsController.fetchRequest.fetchBatchSize = 60
    fetchedController = frc
    observer.attach(to: frc, fetchImmediately: false)
    applySearch()
  }

  private func applySearch() {
    let effective = themeState.isOfflineMode ? .cached : filterCategory
    fetchedController?.search(searchText: searchText, playlistSearchCategory: effective)
    observer.syncFromController()
  }

  private func syncFromRemote(force: Bool) async {
    guard appDelegate.storage.settings.user.isOnlineMode else { return }
    let key = "playlists-\(account.info.ident)"
    await RefreshCoordinator.shared.refreshIfNeeded(key: key, cooldown: 90, force: force) {
      do {
        try await appDelegate.getMeta(account.info).librarySyncer.syncDownPlaylistsWithoutSongs()
      } catch {
        appDelegate.eventLogger.report(topic: "Playlists Sync", error: error, displayPopup: false)
      }
    }
  }

  private func createPlaylist(name: String) async {
    let playlist = appDelegate.storage.main.library.createPlaylist(account: account)
    playlist.name = name
    appDelegate.storage.main.saveContext()
    observer.syncFromController()
    guard appDelegate.storage.settings.user.isOnlineMode else { return }
    do {
      try await appDelegate.getMeta(account.info).librarySyncer
        .syncUpload(playlistToUpdateName: playlist)
      NoticeCenter.shared.show(title: "Playlist Created", subtitle: name, style: .success)
    } catch {
      appDelegate.eventLogger.report(topic: "Playlist Create", error: error, displayPopup: false)
      NoticeCenter.shared.show(title: "Couldn't sync new playlist", style: .error)
    }
  }

  private func deletePlaylist(_ playlist: Playlist) async {
    let id = playlist.id
    let name = playlist.name
    appDelegate.storage.main.library.deletePlaylist(playlist)
    appDelegate.storage.main.saveContext()
    observer.syncFromController()
    guard appDelegate.storage.settings.user.isOnlineMode else { return }
    do {
      try await appDelegate.getMeta(account.info).librarySyncer
        .syncUpload(playlistIdToDelete: id)
      NoticeCenter.shared.show(title: "Deleted Playlist", subtitle: name, style: .info)
    } catch {
      appDelegate.eventLogger.report(topic: "Playlist Delete", error: error, displayPopup: false)
      NoticeCenter.shared.show(title: "Couldn't delete playlist on server", style: .error)
    }
  }
}
