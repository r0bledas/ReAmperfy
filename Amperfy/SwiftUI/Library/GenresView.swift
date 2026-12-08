//
//  GenresView.swift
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

struct GenresView: View {
  let account: Account

  @Environment(AppCoordinator.self)
  private var coordinator
  @Environment(AppThemeState.self)
  private var themeState

  @State
  private var observer = FetchedResultsObserver<GenreMO>()
  @State
  private var fetchedController: GenreFetchedResultsController?
  @State
  private var searchText = ""
  @State
  private var onlyCached = false

  private var genres: [Genre] {
    observer.objects.map { Genre(managedObject: $0) }
  }

  var body: some View {
    Group {
      if genres.isEmpty {
        ContentUnavailableView {
          Label("No Genres", systemImage: "guitars")
        } description: {
          Text(searchText.isEmpty ? "No genres found." : "No genres match \"\(searchText)\".")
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
          ForEach(genres, id: \.managedObject.objectID) { genre in
            GenreRowView(genre: genre)
              .onTapGesture {
                coordinator.navigate(to: .genre(genre.managedObject.objectID))
              }
          }
        }
        .listStyle(.plain)
        .refreshable {
          await syncFromRemote(force: true)
        }
      }
    }
    .navigationTitle("Genres")
    .alwaysVisibleSearchable(text: $searchText, prompt: "Search...")
    .toolbar {
      if !themeState.isOfflineMode {
        ToolbarItem(placement: .topBarTrailing) {
          Toggle(isOn: $onlyCached) {
            Label("Downloaded Only", systemImage: "arrow.down.circle")
          }
        }
      }
    }
    .onAppear {
      if fetchedController == nil {
        onlyCached = themeState.isOfflineMode
        let frc = GenreFetchedResultsController(
          coreDataCompanion: appDelegate.storage.main,
          account: account,
          isGroupedInAlphabeticSections: false
        )
        fetchedController = frc
        observer.attach(to: frc, fetchImmediately: false)
        applySearch()
      }
    }
    .onChange(of: searchText) { _, _ in applySearch() }
    .onChange(of: onlyCached) { _, _ in applySearch() }
    .onChange(of: themeState.isOfflineMode) { _, newValue in
      onlyCached = newValue
      applySearch()
    }
  }

  private func applySearch() {
    let effectiveCached = themeState.isOfflineMode || onlyCached
    fetchedController?.search(searchText: searchText, onlyCached: effectiveCached)
    observer.syncFromController()
  }

  private func syncFromRemote(force: Bool) async {
    guard appDelegate.storage.settings.user.isOnlineMode else { return }
    let key = "genres-\(account.info.ident)"
    await RefreshCoordinator.shared.refreshIfNeeded(key: key, cooldown: 90, force: force) {
      let meta = appDelegate.getMeta(account.info)
      do {
        try await AutoDownloadLibrarySyncer(
          storage: appDelegate.storage,
          account: account,
          librarySyncer: meta.librarySyncer,
          playableDownloadManager: meta.playableDownloadManager
        ).syncNewestLibraryElements()
      } catch {
        appDelegate.eventLogger.report(topic: "Genres Sync", error: error, displayPopup: false)
      }
    }
  }
}
