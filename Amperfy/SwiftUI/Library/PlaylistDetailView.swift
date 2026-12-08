//
//  PlaylistDetailView.swift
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

// MARK: - PlaylistDetailView

struct PlaylistDetailView: View {
  let account: Account
  let playlist: Playlist

  @Environment(PlayerState.self)
  private var playerState
  @Environment(AppThemeState.self)
  private var themeState

  @State
  private var observer = FetchedResultsObserver<PlaylistItemMO>()
  @State
  private var fetchedController: PlaylistItemsFetchedResultsController?
  @State
  private var editMode: EditMode = .inactive
  @State
  private var isShowingAddSongs = false
  @State
  private var isShowingRenameAlert = false
  @State
  private var renameText = ""
  @State
  private var hasLoadedLocal = false

  private var items: [PlaylistItem] {
    observer.objects.map {
      PlaylistItem(library: appDelegate.storage.main.library, managedObject: $0)
    }
  }

  private var isEditable: Bool {
    !themeState.isOfflineMode && !playlist.isSmartPlaylist
  }

  var body: some View {
    let _ = themeState.entityMutationRevision
    List {
      Section {
        headerView
          .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 16, trailing: 16))
          .listRowSeparator(.hidden)
          .listRowBackground(Color.clear)
      }

      if !hasLoadedLocal && items.isEmpty {
        Section {
          SkeletonBackboneRows(count: 6, showArtwork: true)
        }
      } else if items.isEmpty {
        ContentUnavailableView {
          Label("Empty Playlist", systemImage: "music.note.list")
        } description: {
          Text("Tap Add Songs or pull to refresh.")
        }
        .listRowSeparator(.hidden)
      } else {
        Section {
          ForEach(Array(items.enumerated()), id: \.element.managedObject.objectID) { idx, item in
            let playable = item.playable
            if let song = playable.asSong {
              SongRowView(
                song: song,
                showTrackNumber: false,
                showArtwork: true,
                allowsSwipeActions: !editMode.isEditing,
                customPlayContext: playContext(at: idx)
              )
            } else {
              HStack(spacing: 12) {
                EntityArtworkView(entity: playable, cornerRadius: 6)
                  .frame(width: 48, height: 48)
                VStack(alignment: .leading) {
                  Text(playable.title).lineLimit(1)
                  Text(playable.creatorName).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                }
              }
            }
          }
          .onMove { from, to in
            guard isEditable, let sourceIndex = from.first else { return }
            let destinationIndex = to > sourceIndex ? to - 1 : to
            guard sourceIndex != destinationIndex else { return }
            playlist.movePlaylistItem(fromIndex: sourceIndex, to: destinationIndex)
            appDelegate.storage.main.saveContext()
            observer.syncFromController()
            uploadOrder()
          }
          .onDelete { indexSet in
            guard isEditable else { return }
            let descending = indexSet.sorted(by: >)
            for index in descending {
              playlist.remove(at: index)
            }
            appDelegate.storage.main.saveContext()
            observer.syncFromController()
            uploadDeletesSequentially(indices: descending)
          }
        }
      }
    }
    .listStyle(.plain)
    .environment(\.editMode, $editMode)
    .navigationTitle(playlist.name)
    .navigationBarTitleDisplayMode(.inline)
    .refreshable {
      await fetchPlaylist(force: true)
    }
    .toolbar {
      ToolbarItem(placement: .topBarTrailing) {
        HStack(spacing: 12) {
          if isEditable {
            Button {
              withAnimation {
                editMode = editMode.isEditing ? .inactive : .active
              }
            } label: {
              Image(systemName: editMode.isEditing ? "checkmark" : "pencil")
            }
            .accessibilityLabel(editMode.isEditing ? "Done Editing" : "Edit Playlist")
          }

          Menu {
            if isEditable {
              Button {
                isShowingAddSongs = true
              } label: {
                Label("Add Songs", systemImage: "plus")
              }
              Button {
                renameText = playlist.name
                isShowingRenameAlert = true
              } label: {
                Label("Rename Playlist", systemImage: "pencil")
              }
              Button {
                playlist.shuffle()
                appDelegate.storage.main.saveContext()
                observer.syncFromController()
                uploadOrder()
              } label: {
                Label("Shuffle Playlist Order", systemImage: "shuffle")
              }
              Divider()
            }
            EntityMenuContent(container: playlist)
          } label: {
            Image(systemName: "ellipsis.circle")
          }
        }
      }
    }
    .alert("Rename Playlist", isPresented: $isShowingRenameAlert) {
      TextField("Name", text: $renameText)
      Button("Save") {
        let trimmed = renameText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        playlist.name = trimmed
        appDelegate.storage.main.saveContext()
        themeState.notifyEntityMutation()
        Task {
          do {
            try await appDelegate.getMeta(account.info).librarySyncer
              .syncUpload(playlistToUpdateName: playlist)
          } catch {
            appDelegate.eventLogger.report(topic: "Playlist Rename", error: error, displayPopup: false)
            NoticeCenter.shared.show(title: "Couldn't rename playlist on server", style: .error)
          }
        }
      }
      Button("Cancel", role: .cancel) {}
    }
    .sheet(isPresented: $isShowingAddSongs) {
      PlaylistAddSongsSheet(account: account, playlist: playlist) {
        observer.syncFromController()
      }
    }
    .task {
      if fetchedController == nil {
        await Task.yield()
        let frc = PlaylistItemsFetchedResultsController(
          forPlaylist: playlist,
          coreDataCompanion: appDelegate.storage.main,
          isGroupedInAlphabeticSections: false
        )
        frc.fetchResultsController.fetchRequest.fetchBatchSize = 60
        fetchedController = frc
        observer.attach(to: frc, fetchImmediately: false)
        frc.search(onlyCachedSongs: themeState.isOfflineMode)
        observer.syncFromController()
        hasLoadedLocal = true
      }
      await fetchPlaylist(force: false)
    }
    .onChange(of: themeState.isOfflineMode) { _, newValue in
      if newValue {
        editMode = .inactive
      }
      fetchedController?.search(onlyCachedSongs: newValue)
      observer.syncFromController()
    }
  }

  private var headerView: some View {
    VStack(spacing: 14) {
      EntityArtworkView(container: playlist, cornerRadius: 12)
        .frame(width: 210, height: 210)
        .shadow(color: .black.opacity(0.18), radius: 14, y: 6)

      VStack(spacing: 4) {
        Text(playlist.name)
          .font(.title2.bold())
          .multilineTextAlignment(.center)

        Text(
          playlist.info(
            for: nil,
            details: DetailInfoType(type: .short, settings: appDelegate.storage.settings)
          )
        )
        .font(.subheadline)
        .foregroundStyle(.secondary)
      }

      PlayShuffleActionBar(
        isPlayEnabled: !contextSongs.isEmpty,
        isShuffleEnabled: !contextSongs.isEmpty,
        onPlay: {
          EntityActionCoordinator.play(
            container: playlist,
            customContext: PlayContext(containable: playlist, playables: contextSongs),
            playerState: playerState
          )
        },
        onShuffle: {
          EntityActionCoordinator.playShuffled(
            container: playlist,
            customContext: PlayContext(containable: playlist, playables: contextSongs),
            playerState: playerState
          )
        }
      )
    }
    .frame(maxWidth: .infinity)
  }

  private var contextSongs: [AbstractPlayable] {
    fetchedController?.getContextSongs(onlyCachedSongs: themeState.isOfflineMode)
      ?? items.map(\.playable)
  }

  private func playContext(at index: Int) -> PlayContext {
    let list = contextSongs
    let safeIndex = min(index, max(list.count - 1, 0))
    return PlayContext(containable: playlist, index: safeIndex, playables: list)
  }

  private func fetchPlaylist(force: Bool) async {
    guard appDelegate.storage.settings.user.isOnlineMode else { return }
    let key = "playlist-\(playlist.managedObject.objectID)"
    await RefreshCoordinator.shared.refreshIfNeeded(key: key, cooldown: 90, force: force) {
      do {
        let meta = appDelegate.getMeta(account.info)
        try await playlist.fetch(
          storage: appDelegate.storage,
          librarySyncer: meta.librarySyncer,
          playableDownloadManager: meta.playableDownloadManager
        )
      } catch {
        appDelegate.eventLogger.report(topic: "Playlist Sync", error: error, displayPopup: false)
      }
    }
  }

  private func uploadOrder() {
    guard appDelegate.storage.settings.user.isOnlineMode else { return }
    Task { @MainActor in
      do {
        try await appDelegate.getMeta(account.info).librarySyncer
          .syncUpload(playlistToUpdateOrder: playlist)
      } catch {
        appDelegate.eventLogger.report(topic: "Playlist Order Upload", error: error, displayPopup: false)
      }
    }
  }

  private func uploadDeletesSequentially(indices: [Int]) {
    guard appDelegate.storage.settings.user.isOnlineMode else { return }
    Task { @MainActor in
      for index in indices {
        do {
          try await appDelegate.getMeta(account.info).librarySyncer
            .syncUpload(playlistToDeleteSong: playlist, index: index)
        } catch {
          appDelegate.eventLogger.report(topic: "Playlist Delete Item", error: error, displayPopup: false)
          break
        }
      }
    }
  }
}

// MARK: - PlaylistAddSongsSheet

struct PlaylistAddSongsSheet: View {
  let account: Account
  let playlist: Playlist
  let onAdded: () -> ()

  @Environment(\.dismiss)
  private var dismiss
  @State
  private var searchText = ""
  @State
  private var observer = FetchedResultsObserver<SongMO>()
  @State
  private var frc: SongsFetchedResultsController?
  @State
  private var addedIDs: Set<String> = []

  private var songs: [Song] {
    observer.objects.prefix(150).map { Song(managedObject: $0) }
  }

  var body: some View {
    NavigationStack {
      List(songs, id: \.managedObject.objectID) { song in
        HStack(spacing: 12) {
          EntityArtworkView(entity: song, cornerRadius: 6)
            .frame(width: 44, height: 44)
          VStack(alignment: .leading, spacing: 2) {
            Text(song.title).lineLimit(1)
            Text(song.creatorName).font(.caption).foregroundStyle(.secondary).lineLimit(1)
          }
          Spacer()
          Button {
            addSong(song)
          } label: {
            Image(systemName: addedIDs.contains(song.id) ? "checkmark.circle.fill" : "plus.circle.fill")
              .font(.title3)
              .foregroundStyle(addedIDs.contains(song.id) ? .green : Color.accentColor)
          }
          .buttonStyle(.plain)
          .disabled(addedIDs.contains(song.id))
        }
      }
      .listStyle(.plain)
      .alwaysVisibleSearchable(text: $searchText, prompt: "Search...")
      .navigationTitle("Add Songs")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .confirmationAction) {
          Button("Done") { dismiss() }
        }
      }
      .onAppear {
        if frc == nil {
          let controller = SongsFetchedResultsController(
            coreDataCompanion: appDelegate.storage.main,
            account: account,
            sortType: .name,
            isGroupedInAlphabeticSections: false,
            fetchLimit: 150
          )
          frc = controller
          observer.attach(to: controller, fetchImmediately: true)
        }
      }
      .onChange(of: searchText) { _, newValue in
        frc?.search(searchText: newValue, onlyCachedSongs: false, displayFilter: .all)
        observer.syncFromController()
      }
    }
  }

  private func addSong(_ song: Song) {
    guard !addedIDs.contains(song.id) else { return }
    playlist.append(playable: song)
    appDelegate.storage.main.saveContext()
    addedIDs.insert(song.id)
    onAdded()
    Task { @MainActor in
      do {
        try await appDelegate.getMeta(account.info).librarySyncer
          .syncUpload(playlistToAddSongs: playlist, songs: [song])
      } catch {
        appDelegate.eventLogger.report(topic: "Playlist Add Song", error: error, displayPopup: false)
      }
    }
  }
}
