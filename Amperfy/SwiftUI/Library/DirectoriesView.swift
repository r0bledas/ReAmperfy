//
//  DirectoriesView.swift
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

// MARK: - MusicFoldersView

struct MusicFoldersView: View {
  let account: Account

  @Environment(AppCoordinator.self)
  private var coordinator
  @State
  private var observer = FetchedResultsObserver<MusicFolderMO>()
  @State
  private var frc: MusicFolderFetchedResultsController?
  @State
  private var searchText = ""

  private var folders: [MusicFolder] {
    observer.objects.map { MusicFolder(managedObject: $0) }
  }

  var body: some View {
    Group {
      if folders.isEmpty {
        ContentUnavailableView {
          Label("No Music Folders", systemImage: "folder")
        } description: {
          Text(searchText.isEmpty ? "Pull to refresh to sync music folders." : "No folders match \"\(searchText)\".")
        }
      } else {
        List(folders, id: \.managedObject.objectID) { folder in
          Button {
            coordinator.navigate(to: .musicFolder(folder.managedObject.objectID))
          } label: {
            HStack(spacing: 12) {
              Image(systemName: "folder.fill")
                .font(.title2)
                .foregroundStyle(Color.accentColor)
              Text(folder.name)
                .foregroundStyle(.primary)
              Spacer()
              Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.tertiary)
            }
          }
        }
        .listStyle(.plain)
      }
    }
    .navigationTitle("Directories")
    .alwaysVisibleSearchable(text: $searchText, prompt: "Search...")
    .refreshable {
      await syncFolders(force: true)
    }
    .onAppear {
      if frc == nil {
        let controller = MusicFolderFetchedResultsController(
          coreDataCompanion: appDelegate.storage.main,
          account: account,
          isGroupedInAlphabeticSections: false
        )
        frc = controller
        observer.attach(to: controller, fetchImmediately: true)
      }
    }
    .task {
      await syncFolders(force: false)
    }
    .onChange(of: searchText) { _, newValue in
      frc?.search(searchText: newValue)
      observer.syncFromController()
    }
  }

  private func syncFolders(force: Bool) async {
    guard appDelegate.storage.settings.user.isOnlineMode else { return }
    let key = "musicFolders-\(account.info.ident)"
    await RefreshCoordinator.shared.refreshIfNeeded(key: key, cooldown: 120, force: force) {
      do {
        try await appDelegate.getMeta(account.info).librarySyncer.syncMusicFolders()
      } catch {
        appDelegate.eventLogger.report(topic: "Music Folders Sync", error: error, displayPopup: false)
      }
    }
  }
}

// MARK: - IndexesView

struct IndexesView: View {
  let account: Account
  let musicFolder: MusicFolder

  @Environment(AppCoordinator.self)
  private var coordinator
  @State
  private var observer = FetchedResultsObserver<DirectoryMO>()
  @State
  private var frc: MusicFolderDirectoriesFetchedResultsController?
  @State
  private var searchText = ""

  private var directories: [Directory] {
    observer.objects.map { Directory(managedObject: $0) }
  }

  var body: some View {
    Group {
      if directories.isEmpty {
        ContentUnavailableView {
          Label("No Folders", systemImage: "folder")
        } description: {
          Text(searchText.isEmpty ? "Pull to refresh to load folders." : "No folders match \"\(searchText)\".")
        }
      } else {
        List(directories, id: \.managedObject.objectID) { dir in
          DirectoryRowView(directory: dir)
            .onTapGesture {
              coordinator.navigate(to: .directory(dir.managedObject.objectID))
            }
        }
        .listStyle(.plain)
      }
    }
    .navigationTitle(musicFolder.name)
    .navigationBarTitleDisplayMode(.inline)
    .alwaysVisibleSearchable(text: $searchText, prompt: "Search...")
    .refreshable {
      await syncIndexes(force: true)
    }
    .onAppear {
      if frc == nil {
        let controller = MusicFolderDirectoriesFetchedResultsController(
          for: musicFolder,
          coreDataCompanion: appDelegate.storage.main,
          isGroupedInAlphabeticSections: false
        )
        frc = controller
        observer.attach(to: controller, fetchImmediately: true)
      }
    }
    .task {
      await syncIndexes(force: false)
    }
    .onChange(of: searchText) { _, newValue in
      frc?.search(searchText: newValue)
      observer.syncFromController()
    }
  }

  private func syncIndexes(force: Bool) async {
    guard appDelegate.storage.settings.user.isOnlineMode else { return }
    let key = "indexes-\(musicFolder.managedObject.objectID)"
    await RefreshCoordinator.shared.refreshIfNeeded(key: key, cooldown: 120, force: force) {
      do {
        try await appDelegate.getMeta(account.info).librarySyncer.syncIndexes(musicFolder: musicFolder)
      } catch {
        appDelegate.eventLogger.report(topic: "Indexes Sync", error: error, displayPopup: false)
      }
    }
  }
}

// MARK: - DirectoryDetailView

struct DirectoryDetailView: View {
  let account: Account
  let directory: Directory

  @Environment(AppCoordinator.self)
  private var coordinator
  @Environment(PlayerState.self)
  private var playerState
  @Environment(AppThemeState.self)
  private var themeState

  @State
  private var subdirsObserver = FetchedResultsObserver<DirectoryMO>()
  @State
  private var songsObserver = FetchedResultsObserver<SongMO>()
  @State
  private var subdirsFRC: DirectorySubdirectoriesFetchedResultsController?
  @State
  private var songsFRC: DirectorySongsFetchedResultsController?
  @State
  private var searchText = ""

  private var subdirectories: [Directory] {
    subdirsObserver.objects.map { Directory(managedObject: $0) }
  }

  private var songs: [Song] {
    songsObserver.objects.map { Song(managedObject: $0) }
  }

  var body: some View {
    List {
      if !songs.isEmpty {
        Section {
          PlayShuffleActionBar(
            isPlayEnabled: !contextSongs.isEmpty,
            isShuffleEnabled: !contextSongs.isEmpty,
            onPlay: {
              EntityActionCoordinator.play(
                container: directory,
                customContext: PlayContext(containable: directory, playables: contextSongs),
                playerState: playerState
              )
            },
            onShuffle: {
              EntityActionCoordinator.playShuffled(
                container: directory,
                customContext: PlayContext(containable: directory, playables: contextSongs),
                playerState: playerState
              )
            }
          )
          .listRowSeparator(.hidden)
        }
      }

      if !subdirectories.isEmpty {
        Section("Folders") {
          ForEach(subdirectories, id: \.managedObject.objectID) { subdir in
            DirectoryRowView(directory: subdir)
              .onTapGesture {
                coordinator.navigate(to: .directory(subdir.managedObject.objectID))
              }
          }
        }
      }

      if !songs.isEmpty {
        Section("Songs") {
          ForEach(songs, id: \.managedObject.objectID) { song in
            SongRowView(
              song: song,
              showTrackNumber: false,
              showArtwork: true,
              customPlayContext: playContext(for: song)
            )
          }
        }
      } else if subdirectories.isEmpty {
        ContentUnavailableView {
          Label("Empty Folder", systemImage: "folder")
        } description: {
          Text(searchText.isEmpty ? "Pull to refresh to load folder contents." : "No items match \"\(searchText)\".")
        }
        .listRowSeparator(.hidden)
      }
    }
    .listStyle(.plain)
    .navigationTitle(directory.name)
    .navigationBarTitleDisplayMode(.inline)
    .alwaysVisibleSearchable(text: $searchText, prompt: "Search...")
    .refreshable {
      await fetchDirectory(force: true)
    }
    .toolbar {
      ToolbarItem(placement: .topBarTrailing) {
        Menu {
          EntityMenuContent(container: directory)
        } label: {
          Image(systemName: "ellipsis.circle")
        }
      }
    }
    .onAppear {
      if subdirsFRC == nil {
        let dFRC = DirectorySubdirectoriesFetchedResultsController(
          for: directory,
          coreDataCompanion: appDelegate.storage.main,
          isGroupedInAlphabeticSections: false
        )
        let sFRC = DirectorySongsFetchedResultsController(
          for: directory,
          coreDataCompanion: appDelegate.storage.main,
          isGroupedInAlphabeticSections: false
        )
        subdirsFRC = dFRC
        songsFRC = sFRC
        subdirsObserver.attach(to: dFRC, fetchImmediately: true)
        songsObserver.attach(to: sFRC, fetchImmediately: true)
        applySearch()
      }
    }
    .task {
      await fetchDirectory(force: false)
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
      return PlayContext(containable: directory, index: idx, playables: list)
    }
    return PlayContext(containable: song)
  }

  private func applySearch() {
    subdirsFRC?.search(searchText: searchText)
    songsFRC?.search(searchText: searchText, onlyCachedSongs: themeState.isOfflineMode)
    subdirsObserver.syncFromController()
    songsObserver.syncFromController()
  }

  private func fetchDirectory(force: Bool) async {
    guard appDelegate.storage.settings.user.isOnlineMode else { return }
    let key = "directory-\(directory.managedObject.objectID)"
    await RefreshCoordinator.shared.refreshIfNeeded(key: key, cooldown: 120, force: force) {
      do {
        let meta = appDelegate.getMeta(account.info)
        try await directory.fetch(
          storage: appDelegate.storage,
          librarySyncer: meta.librarySyncer,
          playableDownloadManager: meta.playableDownloadManager
        )
      } catch {
        appDelegate.eventLogger.report(topic: "Directory Sync", error: error, displayPopup: false)
      }
    }
  }
}
