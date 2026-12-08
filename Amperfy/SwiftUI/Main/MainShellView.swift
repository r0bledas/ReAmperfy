//
//  MainShellView.swift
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

// MARK: - MainShellView

struct MainShellView: View {
  let account: Account

  @Environment(AppCoordinator.self)
  private var coordinator
  @Environment(AppThemeState.self)
  private var themeState
  @Namespace
  private var nowPlayingNamespace

  var body: some View {
    @Bindable var bindableCoordinator = coordinator

    TabView(selection: $bindableCoordinator.selectedTab) {
      Tab("Home", systemImage: "house.fill", value: AppCoordinator.AppTab.home) {
        NavigationStack(path: $bindableCoordinator.homePath) {
          HomeView(account: account)
            .amperfyDestinations(account: account)
        }
      }

      Tab("Library", systemImage: "square.stack.fill", value: AppCoordinator.AppTab.library) {
        NavigationStack(path: $bindableCoordinator.libraryPath) {
          LibraryRootView(account: account)
            .amperfyDestinations(account: account)
        }
      }

      Tab("Search", systemImage: "magnifyingglass", value: AppCoordinator.AppTab.search, role: .search) {
        NavigationStack(path: $bindableCoordinator.searchPath) {
          SearchView(account: account)
            .amperfyDestinations(account: account)
        }
      }
    }
    .tabViewStyle(.sidebarAdaptable)
    .onChange(of: coordinator.selectedTab) { _, _ in
      AppHaptics.tap()
    }
    .task(id: account.info.ident) {
      try? await Task.sleep(for: .milliseconds(60))
      guard !Task.isCancelled else { return }
      SongsLibraryPreloader.shared.prewarmIfNeeded(account: account)
      ListeningIntelligenceStore.shared.prewarm()
    }
    #if !targetEnvironment(macCatalyst)
      .tabBarMinimizeBehavior(themeState.isToolbarPlayerAutoCollapse ? .onScrollDown : .never)
      .tabViewBottomAccessory {
        MiniPlayerBar()
          .matchedTransitionSource(id: "nowPlaying", in: nowPlayingNamespace)
      }
      .fullScreenCover(isPresented: $bindableCoordinator.isNowPlayingPresented) {
        NowPlayingView(account: account)
          .navigationTransition(.zoom(sourceID: "nowPlaying", in: nowPlayingNamespace))
      }
    #else
      .safeAreaInset(edge: .bottom) {
        MiniPlayerBar()
          .frame(height: 64)
          .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
          .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
              .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5)
          )
          .padding(.horizontal, 16)
          .padding(.bottom, 10)
      }
      .sheet(isPresented: $bindableCoordinator.isNowPlayingPresented) {
        NowPlayingView(account: account)
          .frame(minWidth: 460, idealWidth: 520, minHeight: 680, idealHeight: 740)
      }
    #endif
    .sheet(isPresented: $bindableCoordinator.isSettingsPresented) {
      #if targetEnvironment(macCatalyst)
        VStack(spacing: 0) {
          HStack {
            Text("Settings")
              .font(.headline)
            Spacer()
            Button("Done") {
              coordinator.isSettingsPresented = false
            }
            .buttonStyle(.borderedProminent)
          }
          .padding(.horizontal, 16)
          .padding(.vertical, 10)
          Divider()
          SettingsTabView()
        }
        .frame(minWidth: 680, minHeight: 500)
      #else
        SettingsView(onDismiss: {
          coordinator.isSettingsPresented = false
        })
      #endif
    }
    .sheet(isPresented: $bindableCoordinator.isAccountSheetPresented) {
      AccountSwitcherSheet()
    }
    .sheet(isPresented: $bindableCoordinator.isAddAccountPresented) {
      LoginView(isModal: true)
    }
    .sheet(
      isPresented: Binding(
        get: { !coordinator.isNowPlayingPresented && coordinator.playlistPickerSongs != nil },
        set: { if !$0 { coordinator.playlistPickerSongs = nil } }
      )
    ) {
      if let songs = coordinator.playlistPickerSongs {
        PlaylistPickerSheet(account: account, songsToAdd: songs)
      }
    }
    .sheet(
      isPresented: Binding(
        get: { !coordinator.isNowPlayingPresented && coordinator.lyricsSheetSong != nil },
        set: { if !$0 { coordinator.lyricsSheetSong = nil } }
      )
    ) {
      if let song = coordinator.lyricsSheetSong {
        LyricsSheet(song: song)
      }
    }
    .sheet(
      isPresented: Binding(
        get: { !coordinator.isNowPlayingPresented && coordinator.episodeDetailItem != nil },
        set: { if !$0 { coordinator.episodeDetailItem = nil } }
      )
    ) {
      if let episode = coordinator.episodeDetailItem {
        EpisodeDetailSheet(episode: episode)
      }
    }
    .sheet(
      isPresented: Binding(
        get: { !coordinator.isNowPlayingPresented && coordinator.infoSheetContainer != nil },
        set: { if !$0 { coordinator.infoSheetContainer = nil } }
      )
    ) {
      if let container = coordinator.infoSheetContainer {
        MediaInfoSheet(container: container)
      }
    }
    .alert(
      "Large Download",
      isPresented: Binding(
        get: { !coordinator.isNowPlayingPresented && coordinator.pendingLargeDownload != nil },
        set: { if !$0 { coordinator.pendingLargeDownload = nil } }
      )
    ) {
      Button("Download") {
        if let container = coordinator.pendingLargeDownload {
          EntityActionCoordinator.download(container: container, confirmedLargeDownload: true)
        }
        coordinator.pendingLargeDownload = nil
      }
      Button("Cancel", role: .cancel) {
        coordinator.pendingLargeDownload = nil
      }
    } message: {
      if let container = coordinator.pendingLargeDownload {
        let count = container.playables.filter { !$0.isCached }.count
        Text("This will download \(count) items to your device. Continue?")
      }
    }
  }
}
