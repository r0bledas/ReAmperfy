//
//  PodcastDetailView.swift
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
import SwiftUI

// MARK: - PodcastDetailView

struct PodcastDetailView: View {
  let account: Account
  let podcast: Podcast
  var scrollToEpisodeID: NSManagedObjectID?

  @Environment(PlayerState.self)
  private var playerState
  @Environment(AppThemeState.self)
  private var themeState

  @State
  private var observer = FetchedResultsObserver<PodcastEpisodeMO>()
  @State
  private var frc: PodcastEpisodesFetchedResultsController?
  @State
  private var searchText = ""
  @State
  private var onlyCached = false
  @State
  private var isDescriptionExpanded = false
  @State
  private var didScrollToInitialEpisode = false

  private var episodes: [PodcastEpisode] {
    observer.objects.map { PodcastEpisode(managedObject: $0) }
  }

  var body: some View {
    ScrollViewReader { proxy in
      List {
        Section {
          headerView
            .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 16, trailing: 16))
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
        }

        if episodes.isEmpty {
          ContentUnavailableView {
            Label("No Episodes", systemImage: "mic.fill")
          } description: {
            Text("Pull to refresh to sync episodes.")
          }
          .listRowSeparator(.hidden)
        } else {
          Section("Episodes") {
            ForEach(episodes, id: \.managedObject.objectID) { episode in
              PodcastEpisodeRowView(episode: episode)
                .id(episode.managedObject.objectID)
            }
          }
        }
      }
      .listStyle(.plain)
      .alwaysVisibleSearchable(text: $searchText, prompt: "Search...")
      .refreshable {
        await fetchPodcast(force: true)
      }
      .onChange(of: observer.revision) { _, _ in
        if !didScrollToInitialEpisode,
           let targetID = scrollToEpisodeID,
           episodes.contains(where: { $0.managedObject.objectID == targetID }) {
          didScrollToInitialEpisode = true
          withAnimation {
            proxy.scrollTo(targetID, anchor: .center)
          }
        }
      }
    }
    .navigationTitle(podcast.title)
    .navigationBarTitleDisplayMode(.inline)
    .toolbar {
      ToolbarItem(placement: .topBarTrailing) {
        Menu {
          if !themeState.isOfflineMode {
            Toggle(isOn: $onlyCached) {
              Label("Downloaded Only", systemImage: "arrow.down.circle")
            }
            Divider()
          }
          EntityMenuContent(container: podcast)
        } label: {
          Image(systemName: "ellipsis.circle")
        }
      }
    }
    .onAppear {
      if frc == nil {
        onlyCached = themeState.isOfflineMode
        let controller = PodcastEpisodesFetchedResultsController(
          forPodcast: podcast,
          coreDataCompanion: appDelegate.storage.main,
          isGroupedInAlphabeticSections: false
        )
        frc = controller
        observer.attach(to: controller, fetchImmediately: true)
        applySearch()
      }
    }
    .task {
      await fetchPodcast(force: false)
    }
    .onChange(of: searchText) { _, _ in applySearch() }
    .onChange(of: onlyCached) { _, _ in applySearch() }
    .onChange(of: themeState.isOfflineMode) { _, newValue in
      onlyCached = newValue
      applySearch()
    }
  }

  private var headerView: some View {
    VStack(spacing: 12) {
      EntityArtworkView(container: podcast, cornerRadius: 12)
        .frame(width: 180, height: 180)
        .shadow(color: .black.opacity(0.16), radius: 12, y: 5)

      Text(podcast.title)
        .font(.title2.bold())
        .multilineTextAlignment(.center)

      if !podcast.depiction.isEmpty {
        Text(podcast.depiction)
          .font(.subheadline)
          .foregroundStyle(.secondary)
          .lineLimit(isDescriptionExpanded ? nil : 3)
          .multilineTextAlignment(.center)
          .onTapGesture {
            withAnimation { isDescriptionExpanded.toggle() }
          }
      }

      if let latest = episodes.first {
        Button {
          EntityActionCoordinator.play(container: latest, playerState: playerState)
        } label: {
          Label("Play Latest Episode", systemImage: "play.fill")
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(
              themeState.accentColor,
              in: RoundedRectangle(cornerRadius: 12, style: .continuous)
            )
        }
        .buttonStyle(.plain)
      }
    }
    .frame(maxWidth: .infinity)
  }

  private func applySearch() {
    let effectiveCached = themeState.isOfflineMode || onlyCached
    frc?.search(searchText: searchText, onlyCachedSongs: effectiveCached)
    observer.syncFromController()
  }

  private func fetchPodcast(force: Bool) async {
    guard appDelegate.storage.settings.user.isOnlineMode else { return }
    let key = "podcast-\(podcast.managedObject.objectID)"
    await RefreshCoordinator.shared.refreshIfNeeded(key: key, cooldown: 120, force: force) {
      do {
        let meta = appDelegate.getMeta(account.info)
        try await podcast.fetch(
          storage: appDelegate.storage,
          librarySyncer: meta.librarySyncer,
          playableDownloadManager: meta.playableDownloadManager
        )
      } catch {
        appDelegate.eventLogger.report(topic: "Podcast Sync", error: error, displayPopup: false)
      }
    }
  }
}

// MARK: - EpisodeDetailSheet

struct EpisodeDetailSheet: View {
  let episode: PodcastEpisode

  @Environment(PlayerState.self)
  private var playerState
  @Environment(AppThemeState.self)
  private var themeState
  @Environment(\.dismiss)
  private var dismiss

  private var canPlay: Bool {
    episode.isAvailableToUser() && (!themeState.isOfflineMode || episode.isCached)
  }

  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(alignment: .leading, spacing: 16) {
          HStack(spacing: 14) {
            EntityArtworkView(entity: episode, cornerRadius: 10)
              .frame(width: 80, height: 80)

            VStack(alignment: .leading, spacing: 4) {
              Text(episode.title)
                .font(.headline)
              if let podcastTitle = episode.podcast?.title {
                Text(podcastTitle)
                  .font(.subheadline)
                  .foregroundStyle(.secondary)
              }
              Text(episode.publishDate.formatted(date: .long, time: .omitted))
                .font(.caption)
                .foregroundStyle(.secondary)
            }
          }

          Button {
            EntityActionCoordinator.play(container: episode, playerState: playerState)
            dismiss()
          } label: {
            Label(canPlay ? "Play Episode" : "Unavailable Offline", systemImage: canPlay ? "play.fill" : "wifi.slash")
              .font(.subheadline.weight(.semibold))
              .foregroundStyle(.white)
              .frame(maxWidth: .infinity)
              .padding(.vertical, 12)
              .background(
                themeState.accentColor,
                in: RoundedRectangle(cornerRadius: 12, style: .continuous)
              )
          }
          .buttonStyle(.plain)
          .opacity(canPlay ? 1.0 : 0.45)
          .disabled(!canPlay)

          if let depiction = episode.depiction, !depiction.isEmpty {
            Divider()
            Text(depiction)
              .font(.body)
              .foregroundStyle(.primary)
          }
        }
        .padding()
      }
      .navigationTitle("Episode Details")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .confirmationAction) {
          Button("Done") { dismiss() }
        }
      }
    }
  }
}
