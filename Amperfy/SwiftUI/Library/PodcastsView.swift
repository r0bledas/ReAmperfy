//
//  PodcastsView.swift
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

struct PodcastsView: View {
  let account: Account

  @Environment(AppCoordinator.self)
  private var coordinator
  @Environment(AppThemeState.self)
  private var themeState

  @State
  private var showType: PodcastsShowType = .podcasts
  @State
  private var podcastsObserver = FetchedResultsObserver<PodcastMO>()
  @State
  private var episodesObserver = FetchedResultsObserver<PodcastEpisodeMO>()
  @State
  private var podcastsFRC: PodcastFetchedResultsController?
  @State
  private var episodesFRC: PodcastEpisodesReleaseDateFetchedResultsController?
  @State
  private var searchText = ""
  @State
  private var onlyCached = false

  private var podcasts: [Podcast] {
    podcastsObserver.objects.map { Podcast(managedObject: $0) }
  }

  private var episodes: [PodcastEpisode] {
    episodesObserver.objects.map { PodcastEpisode(managedObject: $0) }
  }

  var body: some View {
    List {
      Section {
        Picker("View", selection: $showType) {
          Text("Shows").tag(PodcastsShowType.podcasts)
          Text("Latest Episodes").tag(PodcastsShowType.episodesSortedByReleaseDate)
        }
        .pickerStyle(.segmented)
        .listRowSeparator(.hidden)
      }

      if showType == .podcasts {
        if podcasts.isEmpty {
          ContentUnavailableView {
            Label("No Podcasts", systemImage: "mic.fill")
          } description: {
            Text("Pull to refresh to sync podcasts.")
          }
          .listRowSeparator(.hidden)
        } else {
          ForEach(podcasts, id: \.managedObject.objectID) { podcast in
            PodcastRowView(podcast: podcast)
              .onTapGesture {
                coordinator.navigate(to: .podcast(podcast.managedObject.objectID))
              }
          }
        }
      } else {
        if episodes.isEmpty {
          ContentUnavailableView {
            Label("No Episodes", systemImage: "mic.fill")
          } description: {
            Text("Pull to refresh to sync latest episodes.")
          }
          .listRowSeparator(.hidden)
        } else {
          ForEach(episodes, id: \.managedObject.objectID) { episode in
            PodcastEpisodeRowView(episode: episode)
          }
        }
      }
    }
    .listStyle(.plain)
    .navigationTitle("Podcasts")
    .alwaysVisibleSearchable(text: $searchText, prompt: "Search...")
    .refreshable {
      await syncFromRemote(force: true)
    }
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
      if podcastsFRC == nil {
        showType = appDelegate.storage.settings.user.podcastsShowSetting
        onlyCached = themeState.isOfflineMode
        let pFRC = PodcastFetchedResultsController(
          coreDataCompanion: appDelegate.storage.main,
          account: account,
          isGroupedInAlphabeticSections: false
        )
        let eFRC = PodcastEpisodesReleaseDateFetchedResultsController(
          coreDataCompanion: appDelegate.storage.main,
          account: account,
          isGroupedInAlphabeticSections: false
        )
        podcastsFRC = pFRC
        episodesFRC = eFRC
        podcastsObserver.attach(to: pFRC, fetchImmediately: true)
        episodesObserver.attach(to: eFRC, fetchImmediately: true)
        applySearch()
      }
    }
    .task {
      await syncFromRemote(force: false)
    }
    .onChange(of: showType) { _, newValue in
      appDelegate.storage.settings.user.podcastsShowSetting = newValue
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
    podcastsFRC?.search(searchText: searchText, onlyCached: effectiveCached)
    episodesFRC?.search(searchText: searchText, onlyCachedSongs: effectiveCached)
    podcastsObserver.syncFromController()
    episodesObserver.syncFromController()
  }

  private func syncFromRemote(force: Bool) async {
    guard appDelegate.storage.settings.user.isOnlineMode else { return }
    let key = "podcasts-\(account.info.ident)"
    await RefreshCoordinator.shared.refreshIfNeeded(key: key, cooldown: 90, force: force) {
      let meta = appDelegate.getMeta(account.info)
      do {
        _ = try await AutoDownloadLibrarySyncer(
          storage: appDelegate.storage,
          account: account,
          librarySyncer: meta.librarySyncer,
          playableDownloadManager: meta.playableDownloadManager
        ).syncNewestPodcastEpisodes()
      } catch {
        appDelegate.eventLogger.report(topic: "Podcasts Sync", error: error, displayPopup: false)
      }
    }
  }
}
