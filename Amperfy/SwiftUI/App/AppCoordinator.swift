//
//  AppCoordinator.swift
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
import Foundation
import Observation
import SwiftUI
import UIKit

// MARK: - AppCoordinator

@MainActor
@Observable
final class AppCoordinator {
  enum RootPhase: Equatable {
    case login
    case sync(Account)
    case update
    case main(Account)

    static func == (lhs: RootPhase, rhs: RootPhase) -> Bool {
      switch (lhs, rhs) {
      case (.login, .login): return true
      case let (.sync(a), .sync(b)): return a.managedObject.objectID == b.managedObject.objectID
      case (.update, .update): return true
      case let (.main(a), .main(b)): return a.managedObject.objectID == b.managedObject.objectID
      default: return false
      }
    }
  }

  enum AppTab: Hashable {
    case home
    case library
    case search
  }

  enum AppRoute: Hashable {
    case libraryCategory(LibraryDisplayType)
    case album(NSManagedObjectID, scrollToSongID: NSManagedObjectID? = nil)
    case artist(NSManagedObjectID)
    case genre(NSManagedObjectID)
    case playlist(NSManagedObjectID)
    case podcast(NSManagedObjectID, scrollToEpisodeID: NSManagedObjectID? = nil)
    case musicFolder(NSManagedObjectID)
    case directory(NSManagedObjectID)
  }

  var phase: RootPhase
  var selectedTab: AppTab = .home
  var homePath = NavigationPath()
  var libraryPath = NavigationPath()
  var searchPath = NavigationPath()

  var isNowPlayingPresented = false
  var isSettingsPresented = false
  var isAccountSheetPresented = false
  var isAddAccountPresented = false
  var playlistPickerSongs: [Song]?
  var lyricsSheetSong: Song?
  var episodeDetailItem: PodcastEpisode?
  var infoSheetContainer: PlayableContainable?
  var pendingLargeDownload: PlayableContainable?
  var isSearchFocused = false

  let playerState: PlayerState
  let noticeCenter: NoticeCenter
  let refreshCoordinator: RefreshCoordinator
  let themeState: AppThemeState
  let settingsBridge: AppSettingsBridge

  private var appDelegate: AppDelegate {
    UIApplication.shared.delegate as! AppDelegate
  }

  init(initialPhase: RootPhase) {
    self.phase = initialPhase
    let playerState = PlayerState(player: AmperKit.shared.player)
    self.playerState = playerState
    self.noticeCenter = NoticeCenter.shared
    self.refreshCoordinator = RefreshCoordinator.shared
    let theme = AppThemeState()
    theme.onEntityMutation = { [weak playerState] in
      playerState?.refreshCurrentMetadata()
    }
    AppThemeState.shared = theme
    self.themeState = theme
    self.settingsBridge = AppSettingsBridge(themeState: theme)
  }

  // MARK: - Root Phase Transitions

  func transitionToLogin() {
    dismissAllModals()
    phase = .login
  }

  func transitionToSync(account: Account) {
    dismissAllModals()
    phase = .sync(account)
  }

  func transitionToUpdate() {
    dismissAllModals()
    phase = .update
  }

  func transitionToMain(account: Account) {
    dismissAllModals()
    homePath = NavigationPath()
    libraryPath = NavigationPath()
    searchPath = NavigationPath()
    selectedTab = .home
    refreshCoordinator.invalidateAll()
    settingsBridge.refreshAccountSettings(accountInfo: account.info)
    themeState.refreshFromStorage()
    phase = .main(account)
  }

  func switchAccount(_ accountInfo: AccountInfo) {
    isAccountSheetPresented = false
    appDelegate.switchAccount(accountInfo: accountInfo)
  }

  func dismissAllModals() {
    isNowPlayingPresented = false
    isSettingsPresented = false
    isAccountSheetPresented = false
    isAddAccountPresented = false
    playlistPickerSongs = nil
    lyricsSheetSong = nil
    episodeDetailItem = nil
    infoSheetContainer = nil
    pendingLargeDownload = nil
  }

  // MARK: - Navigation

  func navigate(to route: AppRoute) {
    if isNowPlayingPresented {
      isNowPlayingPresented = false
    }
    switch selectedTab {
    case .home:
      homePath.append(route)
    case .library:
      libraryPath.append(route)
    case .search:
      searchPath.append(route)
    }
  }

  func openInLibrary(_ route: AppRoute) {
    dismissAllModals()
    selectedTab = .library
    libraryPath = NavigationPath()
    libraryPath.append(route)
  }

  func openSearch() {
    dismissAllModals()
    selectedTab = .search
    searchPath = NavigationPath()
    isSearchFocused = true
  }

  func presentNowPlaying(_ direction: PopupPlayerDirection) {
    switch direction {
    case .open:
      isNowPlayingPresented = true
    case .close:
      isNowPlayingPresented = false
    case .toggle:
      isNowPlayingPresented.toggle()
    }
  }

  func openPlaylistPicker(for songs: [Song]) {
    guard !songs.isEmpty else { return }
    playlistPickerSongs = songs
  }

  func openLyrics(for song: Song) {
    lyricsSheetSong = song
  }

  func openEpisodeDetail(_ episode: PodcastEpisode) {
    episodeDetailItem = episode
  }

  func openInfo(for container: PlayableContainable) {
    infoSheetContainer = container
  }
}

// MARK: - SwiftUIMainHostController

/// Root UIHostingController bridging `SceneDelegate` / `AppDelegate` commands to `AppCoordinator`.
@MainActor
final class SwiftUIMainHostController: UIHostingController<AnyView>, MainSceneHostingViewController, UIGestureRecognizerDelegate {
  let coordinator: AppCoordinator
  private var lastGlobalHapticDate: Date = .distantPast

  init(coordinator: AppCoordinator) {
    self.coordinator = coordinator
    super.init(rootView: AnyView(RootAppView(coordinator: coordinator)))
  }

  @available(*, unavailable)
  required init?(coder aDecoder: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  override func viewDidLoad() {
    super.viewDidLoad()
    #if !targetEnvironment(macCatalyst)
      let tap = UITapGestureRecognizer(target: self, action: #selector(handleGlobalTap))
      tap.cancelsTouchesInView = false
      tap.delaysTouchesBegan = false
      tap.delaysTouchesEnded = false
      tap.delegate = self
      view.addGestureRecognizer(tap)
    #endif
  }

  @objc
  private func handleGlobalTap() {
    guard let theme = AppThemeState.shared,
          theme.isHapticsEnabled,
          theme.isGlobalButtonHapticsEnabled
    else { return }
    let now = Date()
    guard now.timeIntervalSince(lastGlobalHapticDate) > 0.06 else { return }
    lastGlobalHapticDate = now
    Haptics.light.vibrate(isHapticsEnabled: true)
  }

  nonisolated func gestureRecognizer(
    _ gestureRecognizer: UIGestureRecognizer,
    shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
  ) -> Bool {
    true
  }

  func navigateInLibrary(route: AppCoordinator.AppRoute) {
    coordinator.openInLibrary(route)
  }

  func displaySearch() {
    coordinator.openSearch()
  }

  func visualizePopupPlayer(
    direction: PopupPlayerDirection,
    animated: Bool,
    completion completionBlock: (() -> ())?
  ) {
    coordinator.presentNowPlaying(direction)
    completionBlock?()
  }
}
