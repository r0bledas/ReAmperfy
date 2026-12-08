//
//  HomeView.swift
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
import Observation
import SwiftUI
import UIKit

// MARK: - HomeViewModel

@MainActor
@Observable
final class HomeViewModel {
  let account: Account
  private let homeManager: HomeManager
  private(set) var orderedSections: [HomeSection] = []
  private(set) var sectionItems: [HomeSection: [HomeItem]] = [:]

  private var appDelegate: AppDelegate {
    UIApplication.shared.delegate as! AppDelegate
  }

  init(account: Account) {
    self.account = account
    let appDel = UIApplication.shared.delegate as! AppDelegate
    self.homeManager = HomeManager(
      account: account,
      storage: appDel.storage,
      getMeta: appDel.getMeta,
      eventLogger: appDel.eventLogger
    )
    self.homeManager.applySnapshotCB = { [weak self] in
      self?.syncFromManager()
    }
    self.homeManager.createFetchController()
    syncFromManager()
  }

  func syncFromManager() {
    orderedSections = homeManager.orderedVisibleSections
    var deduplicated: [HomeSection: [HomeItem]] = [:]
    for section in orderedSections {
      var seen = Set<String>()
      let items = (homeManager.data[section] ?? []).filter { seen.insert($0.id).inserted }
      deduplicated[section] = items
    }
    sectionItems = deduplicated
  }

  func refreshIfNeeded(force: Bool = false) async {
    await homeManager.refreshFromRemote(force: force)
  }

  func reloadForOfflineModeChange() {
    homeManager.createFetchController()
    syncFromManager()
  }

  func updateSections(order: [HomeSection], visible: [HomeSection]) {
    homeManager.orderedVisibleSections = visible
    appDelegate.storage.settings.accounts.updateSetting(account.info) { accountSettings in
      accountSettings.homeSections = visible
      accountSettings.homeSectionOrder = order
    }
    homeManager.createFetchController()
    syncFromManager()
    Task {
      await homeManager.refreshFromRemote(force: true)
    }
  }

  func refreshRandomSection(_ section: HomeSection) {
    Task { @MainActor in
      let offline = homeManager.isOfflineMode
      switch section {
      case .randomAlbums:
        await homeManager.updateRandomAlbums(isOfflineMode: offline)
      case .randomArtists:
        await homeManager.updateRandomArtists(isOfflineMode: offline)
      case .randomGenres:
        await homeManager.updateRandomGenres()
      case .randomSongs:
        await homeManager.updateRandomSongs(isOfflineMode: offline)
      default:
        break
      }
    }
  }
}

// MARK: - HomeView

struct HomeView: View {
  let account: Account

  @Environment(AppCoordinator.self)
  private var coordinator
  @Environment(PlayerState.self)
  private var playerState
  @Environment(AppThemeState.self)
  private var themeState

  @State
  private var viewModel: HomeViewModel?
  @State
  private var isShowingEditor = false

  var body: some View {
    Group {
      if let vm = viewModel {
        let nonEmptySections = vm.orderedSections.filter { !(vm.sectionItems[$0]?.isEmpty ?? true) }
        if nonEmptySections.isEmpty && themeState.homeShortcuts.isEmpty {
          ContentUnavailableView {
            Label("Nothing on Home Yet", systemImage: "house")
          } description: {
            Text("Pull to refresh or tap Edit to choose which sections appear here.")
          } actions: {
            Button {
              isShowingEditor = true
            } label: {
              Text("Customize Home")
                .foregroundStyle(.white)
            }
            .buttonStyle(.borderedProminent)
          }
        } else {
          ScrollView {
            LazyVStack(alignment: .leading, spacing: 24) {
              if !themeState.homeShortcuts.isEmpty {
                VStack(spacing: 8) {
                  ForEach(themeState.homeShortcuts, id: \.self) { category in
                    Button {
                      AppHaptics.tap()
                      coordinator.navigate(to: .libraryCategory(category))
                    } label: {
                      HStack(spacing: 12) {
                        Image(uiImage: category.image)
                          .renderingMode(.template)
                          .resizable()
                          .scaledToFit()
                          .frame(width: 22, height: 22)
                          .foregroundStyle(themeState.accentColor)

                        Text(category.displayName)
                          .font(.body.weight(.medium))
                          .foregroundStyle(.primary)

                        Spacer()

                        Image(systemName: "chevron.right")
                          .font(.caption.weight(.semibold))
                          .foregroundStyle(.tertiary)
                      }
                      .padding(.horizontal, 16)
                      .padding(.vertical, 13)
                      .background(
                        Color(.secondarySystemGroupedBackground),
                        in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                      )
                      .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(.plain)
                  }
                }
                .padding(.horizontal, 16)
              }

              ForEach(nonEmptySections, id: \.self) { section in
                let items = vm.sectionItems[section] ?? []
                VStack(alignment: .leading, spacing: 10) {
                  HStack {
                    if let destination = libraryCategory(for: section) {
                      Button {
                        coordinator.navigate(to: .libraryCategory(destination))
                      } label: {
                        HStack(spacing: 4) {
                          Text(section.title)
                            .font(.title3.bold())
                            .foregroundStyle(.primary)
                          Image(systemName: "chevron.right")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.tertiary)
                        }
                      }
                      .buttonStyle(.plain)
                    } else {
                      Text(section.title)
                        .font(.title3.bold())
                    }
                    Spacer()
                    if section.isRandomSection {
                      Button {
                        AppHaptics.tap()
                        vm.refreshRandomSection(section)
                      } label: {
                        Image(systemName: "arrow.clockwise")
                          .font(.subheadline.weight(.semibold))
                      }
                      .accessibilityLabel("Refresh \(section.title)")
                    }
                  }
                  .padding(.horizontal, 16)

                  ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(alignment: .top, spacing: 14) {
                      ForEach(items) { item in
                        MediaCardView(container: item.playableContainable, width: 152)
                          .onTapGesture {
                            handleTap(on: item.playableContainable)
                          }
                      }
                    }
                    .scrollTargetLayout()
                    .padding(.horizontal, 16)
                  }
                  .scrollTargetBehavior(.viewAligned)
                }
              }
            }
            .padding(.vertical, 12)
          }
          .refreshable {
            await vm.refreshIfNeeded(force: true)
          }
        }
      } else {
        ProgressView()
      }
    }
    .navigationTitle("Home")
    .toolbar {
      ToolbarItem(placement: .topBarLeading) {
        AccountToolbarButton()
      }
      ToolbarItemGroup(placement: .topBarTrailing) {
        SyncLibraryToolbarButton()
        Button {
          AppHaptics.tap()
          isShowingEditor = true
        } label: {
          Image(systemName: "pencil")
        }
        .accessibilityLabel("Edit Home")
      }
    }
    .sheet(isPresented: $isShowingEditor) {
      if let vm = viewModel {
        HomeSectionsEditorSheet(
          initialOrder: appDelegate.storage.settings.accounts.getSetting(account.info).read
            .homeSectionOrder,
          initialVisible: vm.orderedSections,
          initialShortcuts: themeState.homeShortcuts
        ) { newOrder, newVisible, newShortcuts in
          vm.updateSections(order: newOrder, visible: newVisible)
          coordinator.settingsBridge.settings.homeShortcuts = newShortcuts
        }
      }
    }
    .task {
      if viewModel == nil {
        viewModel = HomeViewModel(account: account)
      }
      await viewModel?.refreshIfNeeded(force: false)
      try? await Task.sleep(for: .milliseconds(120))
      guard !Task.isCancelled else { return }
      SongsLibraryPreloader.shared.prewarmIfNeeded(account: account)
    }
    .onChange(of: themeState.isOfflineMode) { _, _ in
      viewModel?.reloadForOfflineModeChange()
      Task {
        await viewModel?.refreshIfNeeded(force: false)
      }
    }
  }

  private func libraryCategory(for section: HomeSection) -> LibraryDisplayType? {
    switch section {
    case .recentlyPlayedAlbums: .recentAlbums
    case .newestAlbums: .newestAlbums
    case .lastTimePlayedPlaylists: .playlists
    case .podcasts, .newestPodcastEpisodes: .podcasts
    case .radios: .radios
    case .randomAlbums: .albums
    case .randomArtists: .artists
    case .randomGenres: .genres
    case .randomSongs: .songs
    }
  }

  private func handleTap(on container: PlayableContainable) {
    if let album = container as? Album {
      coordinator.navigate(to: .album(album.managedObject.objectID))
    } else if let artist = container as? Artist {
      coordinator.navigate(to: .artist(artist.managedObject.objectID))
    } else if let playlist = container as? Playlist {
      coordinator.navigate(to: .playlist(playlist.managedObject.objectID))
    } else if let song = container as? Song {
      EntityActionCoordinator.play(container: song, playerState: playerState)
    } else if let episode = container as? PodcastEpisode, let podcast = episode.podcast {
      coordinator.navigate(
        to: .podcast(podcast.managedObject.objectID, scrollToEpisodeID: episode.managedObject.objectID)
      )
    } else if let podcast = container as? Podcast {
      coordinator.navigate(to: .podcast(podcast.managedObject.objectID))
    } else if let radio = container as? Radio {
      EntityActionCoordinator.play(container: radio, playerState: playerState)
    } else if let genre = container as? Genre {
      coordinator.navigate(to: .genre(genre.managedObject.objectID))
    }
  }
}
