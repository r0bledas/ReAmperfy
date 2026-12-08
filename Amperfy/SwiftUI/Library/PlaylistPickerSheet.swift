//
//  PlaylistPickerSheet.swift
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

struct PlaylistPickerSheet: View {
  let account: Account
  let songsToAdd: [Song]

  @Environment(\.dismiss)
  private var dismiss
  @State
  private var observer = FetchedResultsObserver<PlaylistMO>()
  @State
  private var frc: PlaylistSelectorFetchedResultsController?
  @State
  private var searchText = ""
  @State
  private var isShowingNewPlaylist = false
  @State
  private var newPlaylistName = ""
  @State
  private var isUploading = false

  private var playlists: [Playlist] {
    observer.objects.map {
      Playlist(library: appDelegate.storage.main.library, managedObject: $0)
    }
  }

  var body: some View {
    NavigationStack {
      List {
        Section {
          Button {
            newPlaylistName = ""
            isShowingNewPlaylist = true
          } label: {
            Label("New Playlist…", systemImage: "plus.circle.fill")
              .font(.body.weight(.medium))
          }
        }

        Section("Playlists") {
          ForEach(playlists, id: \.managedObject.objectID) { playlist in
            Button {
              Task { await add(to: playlist) }
            } label: {
              HStack(spacing: 12) {
                EntityArtworkView(container: playlist, cornerRadius: 6)
                  .frame(width: 44, height: 44)
                VStack(alignment: .leading, spacing: 2) {
                  Text(playlist.name)
                    .foregroundStyle(.primary)
                  Text("\(playlist.songCount) \(playlist.songCount == 1 ? "Song" : "Songs")")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
              }
            }
            .disabled(isUploading)
          }
        }
      }
      .alwaysVisibleSearchable(text: $searchText, prompt: "Search...")
      .navigationTitle("Add to Playlist")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("Cancel") { dismiss() }
        }
      }
      .alert("New Playlist", isPresented: $isShowingNewPlaylist) {
        TextField("Playlist Name", text: $newPlaylistName)
        Button("Create & Add") {
          let trimmed = newPlaylistName.trimmingCharacters(in: .whitespacesAndNewlines)
          guard !trimmed.isEmpty else { return }
          Task { await createAndAdd(name: trimmed) }
        }
        Button("Cancel", role: .cancel) {}
      }
      .onAppear {
        if frc == nil {
          let controller = PlaylistSelectorFetchedResultsController(
            coreDataCompanion: appDelegate.storage.main,
            account: account,
            sortType: .name,
            isGroupedInAlphabeticSections: false
          )
          frc = controller
          observer.attach(to: controller, fetchImmediately: true)
        }
      }
      .onChange(of: searchText) { _, newValue in
        frc?.search(searchText: newValue)
        observer.syncFromController()
      }
    }
  }

  @MainActor
  private func add(to playlist: Playlist) async {
    isUploading = true
    defer { isUploading = false }
    let uniqueSongs = playlist.notContaines(playables: songsToAdd).compactMap { $0.asSong }
    let toInsert = uniqueSongs.isEmpty ? songsToAdd : uniqueSongs
    playlist.append(playables: toInsert)
    appDelegate.storage.main.saveContext()
    do {
      try await appDelegate.getMeta(account.info).librarySyncer
        .syncUpload(playlistToAddSongs: playlist, songs: toInsert)
      NoticeCenter.shared.show(
        title: "Added to \(playlist.name)",
        subtitle: "\(toInsert.count) \(toInsert.count == 1 ? "song" : "songs")",
        systemImage: "checkmark.circle.fill",
        style: .success
      )
      dismiss()
    } catch {
      appDelegate.eventLogger.report(topic: "Add to Playlist", error: error, displayPopup: false)
      NoticeCenter.shared.show(title: "Couldn't add to playlist", style: .error)
    }
  }

  @MainActor
  private func createAndAdd(name: String) async {
    isUploading = true
    defer { isUploading = false }
    let playlist = appDelegate.storage.main.library.createPlaylist(account: account)
    playlist.name = name
    appDelegate.storage.main.saveContext()
    do {
      try await appDelegate.getMeta(account.info).librarySyncer
        .syncUpload(playlistToUpdateName: playlist)
      await add(to: playlist)
    } catch {
      appDelegate.storage.main.library.deletePlaylist(playlist)
      appDelegate.storage.main.saveContext()
      appDelegate.eventLogger.report(topic: "Create Playlist", error: error, displayPopup: false)
      NoticeCenter.shared.show(title: "Couldn't create playlist", style: .error)
    }
  }
}
