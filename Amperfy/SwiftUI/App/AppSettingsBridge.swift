//
//  AppSettingsBridge.swift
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
import Combine
import Foundation
import Observation
import SwiftUI
import UIKit

// MARK: - AppHaptics

/// Action-bound haptic helper so haptics only fire when a button or song playback actually executes
/// (never on cancelled touches, swipes, or scrolls).
@MainActor
enum AppHaptics {
  private static var lastHapticDate: Date = .distantPast

  static func tap() {
    #if !targetEnvironment(macCatalyst)
      guard let theme = AppThemeState.shared,
            theme.isHapticsEnabled,
            theme.isGlobalButtonHapticsEnabled
      else { return }
      let now = Date()
      guard now.timeIntervalSince(lastHapticDate) > 0.05 else { return }
      lastHapticDate = now
      Haptics.light.vibrate(isHapticsEnabled: true)
    #endif
  }
}

// MARK: - AppThemeState

/// Observable mirror of frequently read display/behavior settings for SwiftUI views.
@MainActor
@Observable
final class AppThemeState {
  static weak var shared: AppThemeState?

  var accentColor: Color = .blue
  var isOfflineMode = false
  var isToolbarPlayerAutoCollapse = true
  var isShowDetailedInfo = false
  var isShowSongDuration = false
  var isShowAlbumDuration = false
  var isShowArtistDuration = false
  var isShowRating = false
  var isPlayerShuffleButtonEnabled = true
  var isShowMusicPlayerSkipButtons = false
  var isLyricsSmoothScrolling = true
  var isHapticsEnabled = true
  var isShowRowFavoriteButton = false
  var isAlwaysShowSongArtwork = false
  var isShowFullAudioQualityDetails = false
  var isShowLyricsButton = false
  var isShowSpeedControlInPlayer = false
  var isShowMusicPodcastSwitcher = false
  var isShowAudioVisualizer = false
  var isShowAdvancedQueueActions = false
  var isShowDownloadedSearchScope = false
  var searchCategoryOrder: [SearchCategory] = SearchCategory.defaultOrder
  var isGlobalButtonHapticsEnabled = true
  var homeShortcuts: [LibraryDisplayType] = [.songs]
  var playHistoryPolicy = PlayHistoryRetentionPolicy()
  var miniPlayerProgressColorMode: MiniPlayerProgressColorMode = .accent
  var miniPlayerProgressCustomColor: Color = .blue
  var isListeningIntelligenceEnabled = true
  var isSmartShuffleEnabled = true
  var isAutoplayEnabled = false
  var nonstopPlaybackMode: NonstopPlaybackMode = .relatedSongs
  var appearanceMode: UIUserInterfaceStyle = .unspecified
  var libraryDisplaySettings: LibraryDisplaySettings = .defaultSettings
  var albumsStyle: AlbumsDisplayStyle = .defaultValue
  var albumsGridSize = 3
  var themePreference: ThemePreference = .defaultValue
  /// Incremented when CoreData entity metadata (favorite, rating, cache status) mutates
  /// so SwiftUI rows and detail headers update immediately.
  var entityMutationRevision = 0
  @ObservationIgnored
  var onEntityMutation: (() -> ())?

  func notifyEntityMutation() {
    entityMutationRevision &+= 1
    onEntityMutation?()
  }

  @ObservationIgnored
  private var appDelegateRef: AppDelegate {
    UIApplication.shared.delegate as! AppDelegate
  }

  func refreshFromStorage() {
    let storage = appDelegateRef.storage
    let user = storage.settings.user
    let activeSetting = storage.settings.accounts.activeSetting.read

    themePreference = activeSetting.themePreference
    accentColor = activeSetting.themePreference.asSwiftUIColor
    libraryDisplaySettings = activeSetting.libraryDisplaySettings
    isOfflineMode = user.isOfflineMode
    isToolbarPlayerAutoCollapse = user.isToolbarPlayerAutoCollapse
    isShowDetailedInfo = user.isShowDetailedInfo
    isShowSongDuration = user.isShowSongDuration
    isShowAlbumDuration = user.isShowAlbumDuration
    isShowArtistDuration = user.isShowArtistDuration
    isShowRating = user.isShowRating
    isPlayerShuffleButtonEnabled = user.isPlayerShuffleButtonEnabled
    isShowMusicPlayerSkipButtons = user.isShowMusicPlayerSkipButtons
    isLyricsSmoothScrolling = user.isLyricsSmoothScrolling
    isHapticsEnabled = user.isHapticsEnabled
    isShowRowFavoriteButton = UserDefaults.standard.bool(forKey: AppSettingsBridge.showRowFavoriteButtonKey)
    isAlwaysShowSongArtwork = UserDefaults.standard.bool(forKey: AppSettingsBridge.alwaysShowSongArtworkKey)
    isShowFullAudioQualityDetails = UserDefaults.standard.bool(forKey: AppSettingsBridge.showFullAudioQualityDetailsKey)
    isShowLyricsButton = UserDefaults.standard.bool(forKey: AppSettingsBridge.showLyricsButtonKey)
    isShowSpeedControlInPlayer = UserDefaults.standard.bool(forKey: AppSettingsBridge.showSpeedControlInPlayerKey)
    isShowMusicPodcastSwitcher = UserDefaults.standard.bool(forKey: AppSettingsBridge.showMusicPodcastSwitcherKey)
    isShowAudioVisualizer = UserDefaults.standard.bool(forKey: AppSettingsBridge.showAudioVisualizerKey)
    isShowAdvancedQueueActions = UserDefaults.standard.bool(forKey: AppSettingsBridge.showAdvancedQueueActionsKey)
    isShowDownloadedSearchScope = UserDefaults.standard.bool(forKey: AppSettingsBridge.showDownloadedSearchScopeKey)
    searchCategoryOrder = AppSettingsBridge.loadSearchCategoryOrder()
    isGlobalButtonHapticsEnabled = UserDefaults.standard.object(forKey: AppSettingsBridge.globalButtonHapticsKey) as? Bool ?? true
    homeShortcuts = AppSettingsBridge.loadHomeShortcuts()
    playHistoryPolicy = AppSettingsBridge.loadPlayHistoryPolicy()
    miniPlayerProgressColorMode = AppSettingsBridge.loadProgressColorMode()
    miniPlayerProgressCustomColor = AppSettingsBridge.loadProgressCustomColor()
    isListeningIntelligenceEnabled = UserDefaults.standard.object(
      forKey: AppSettingsBridge.listeningIntelligenceEnabledKey
    ) as? Bool ?? true
    isSmartShuffleEnabled = UserDefaults.standard.object(
      forKey: AppSettingsBridge.smartShuffleEnabledKey
    ) as? Bool ?? true
    isAutoplayEnabled = user.isAutoplayEnabled
    if let rawMode = UserDefaults.standard.string(forKey: AppSettingsBridge.nonstopPlaybackModeKey),
       let mode = NonstopPlaybackMode(rawValue: rawMode) {
      nonstopPlaybackMode = mode
    } else {
      nonstopPlaybackMode = .relatedSongs
    }
    appearanceMode = user.appearanceMode
    albumsStyle = user.albumsStyleSetting
    albumsGridSize = user.albumsGridSizeSetting
  }
}

// MARK: - AppSettingsBridge

/// Bridges the existing `Settings` ObservableObject (used by all Settings SwiftUI subviews)
/// with `AmperfyKit`'s `PersistentStorage` and `PlayerFacade`, replacing `SettingsHostVC`.
@MainActor
final class AppSettingsBridge: NSObject {
  static let showRowFavoriteButtonKey = "reamperfy.showRowFavoriteButton"
  static let alwaysShowSongArtworkKey = "reamperfy.alwaysShowSongArtwork"
  static let nonstopPlaybackModeKey = "reamperfy.nonstopPlaybackMode"
  static let showFullAudioQualityDetailsKey = "reamperfy.showFullAudioQualityDetails"
  static let showLyricsButtonKey = "reamperfy.showLyricsButton"
  static let showSpeedControlInPlayerKey = "reamperfy.showSpeedControlInPlayer"
  static let showMusicPodcastSwitcherKey = "reamperfy.showMusicPodcastSwitcher"
  static let showAudioVisualizerKey = "reamperfy.showAudioVisualizer"
  static let showAdvancedQueueActionsKey = "reamperfy.showAdvancedQueueActions"
  static let showDownloadedSearchScopeKey = "reamperfy.showDownloadedSearchScope"
  static let searchCategoryOrderKey = "reamperfy.searchCategoryOrder"
  static let globalButtonHapticsKey = "reamperfy.globalButtonHaptics"
  static let homeShortcutsKey = "reamperfy.homeShortcuts"
  static let playHistoryPolicyKey = "reamperfy.playHistoryPolicy"
  static let progressColorModeKey = "reamperfy.progressColorMode"
  static let progressCustomColorKey = "reamperfy.progressCustomColorRGBA"
  static let listeningIntelligenceEnabledKey = "reamperfy.listeningIntelligenceEnabled"
  static let smartShuffleEnabledKey = "reamperfy.smartShuffleEnabled"

  static func loadProgressColorMode() -> MiniPlayerProgressColorMode {
    guard let raw = UserDefaults.standard.string(forKey: progressColorModeKey),
          let mode = MiniPlayerProgressColorMode(rawValue: raw)
    else {
      return .accent
    }
    return mode
  }

  static func loadProgressCustomColor() -> Color {
    guard let rgba = UserDefaults.standard.array(forKey: progressCustomColorKey) as? [Double],
          rgba.count == 4
    else {
      return .blue
    }
    return Color(.sRGB, red: rgba[0], green: rgba[1], blue: rgba[2], opacity: rgba[3])
  }

  static func saveProgressCustomColor(_ color: Color) {
    let uiColor = UIColor(color)
    var r: CGFloat = 0
    var g: CGFloat = 0
    var b: CGFloat = 0
    var a: CGFloat = 1
    uiColor.getRed(&r, green: &g, blue: &b, alpha: &a)
    UserDefaults.standard.set([Double(r), Double(g), Double(b), Double(a)], forKey: progressCustomColorKey)
  }

  static func loadHomeShortcuts() -> [LibraryDisplayType] {
    guard let raw = UserDefaults.standard.array(forKey: homeShortcutsKey) as? [Int] else {
      return [.songs]
    }
    return raw.compactMap { LibraryDisplayType(rawValue: $0) }
  }

  static func saveHomeShortcuts(_ shortcuts: [LibraryDisplayType]) {
    UserDefaults.standard.set(shortcuts.map(\.rawValue), forKey: homeShortcutsKey)
  }

  static func loadPlayHistoryPolicy() -> PlayHistoryRetentionPolicy {
    guard let data = UserDefaults.standard.data(forKey: playHistoryPolicyKey),
          let decoded = try? JSONDecoder().decode(PlayHistoryRetentionPolicy.self, from: data)
    else {
      return PlayHistoryRetentionPolicy()
    }
    return decoded
  }

  static func savePlayHistoryPolicy(_ policy: PlayHistoryRetentionPolicy) {
    if let data = try? JSONEncoder().encode(policy) {
      UserDefaults.standard.set(data, forKey: playHistoryPolicyKey)
    }
  }

  static func loadSearchCategoryOrder() -> [SearchCategory] {
    guard let raw = UserDefaults.standard.stringArray(forKey: searchCategoryOrderKey) else {
      return SearchCategory.defaultOrder
    }
    var parsed = raw.compactMap { SearchCategory(rawValue: $0) }
    for cat in SearchCategory.defaultOrder where !parsed.contains(cat) {
      parsed.append(cat)
    }
    return parsed
  }

  static func saveSearchCategoryOrder(_ order: [SearchCategory]) {
    UserDefaults.standard.set(order.map(\.rawValue), forKey: searchCategoryOrderKey)
  }

  let settings = Settings()
  let themeState: AppThemeState
  private var cancellables: Set<AnyCancellable> = []
  private var accountNotificationHandler: AccountNotificationHandler?

  init(themeState: AppThemeState) {
    self.themeState = themeState
    super.init()
    setupBindings()
  }

  func setupBindings() {
    cancellables.removeAll()
    loadFromStorage()

    accountNotificationHandler = AccountNotificationHandler(
      storage: appDelegate.storage,
      notificationHandler: appDelegate.notificationHandler
    )
    accountNotificationHandler?.registerCallbackForActiveAccountChange { [weak self] accountInfo in
      guard let self else { return }
      refreshAccountSettings(accountInfo: accountInfo)
      themeState.refreshFromStorage()
    }

    appDelegate.notificationHandler.register(
      self,
      selector: #selector(handleOfflineModeChanged),
      name: .offlineModeChanged,
      object: nil
    )
    appDelegate.notificationHandler.register(
      self,
      selector: #selector(handleLibraryItemsChanged),
      name: .LibraryItemsChanged,
      object: nil
    )
    appDelegate.notificationHandler.register(
      self,
      selector: #selector(handleDownloadFinished),
      name: .downloadFinishedSuccess,
      object: nil
    )

    NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)
      .sink { _ in
        Task { @MainActor in
          ListeningIntelligenceStore.shared.flushOnAppBackground()
        }
      }
      .store(in: &cancellables)

    NotificationCenter.default.publisher(for: UIApplication.willTerminateNotification)
      .sink { _ in
        Task { @MainActor in
          ListeningIntelligenceStore.shared.flushOnAppBackground()
        }
      }
      .store(in: &cancellables)

    settings.$isOfflineMode
      .dropFirst()
      .sink { [weak self] newValue in
        guard let self else { return }
        appDelegate.switchOnlineOfflineMode(isOfflineMode: newValue)
        themeState.isOfflineMode = newValue
      }
      .store(in: &cancellables)

    settings.$isShowDetailedInfo
      .dropFirst()
      .sink { [weak self] newValue in
        guard let self else { return }
        appDelegate.storage.settings.user.isShowDetailedInfo = newValue
        themeState.isShowDetailedInfo = newValue
      }
      .store(in: &cancellables)

    settings.$isShowSongDuration
      .dropFirst()
      .sink { [weak self] newValue in
        guard let self else { return }
        appDelegate.storage.settings.user.isShowSongDuration = newValue
        themeState.isShowSongDuration = newValue
      }
      .store(in: &cancellables)

    settings.$isShowAlbumDuration
      .dropFirst()
      .sink { [weak self] newValue in
        guard let self else { return }
        appDelegate.storage.settings.user.isShowAlbumDuration = newValue
        themeState.isShowAlbumDuration = newValue
      }
      .store(in: &cancellables)

    settings.$isShowArtistDuration
      .dropFirst()
      .sink { [weak self] newValue in
        guard let self else { return }
        appDelegate.storage.settings.user.isShowArtistDuration = newValue
        themeState.isShowArtistDuration = newValue
      }
      .store(in: &cancellables)

    settings.$isShowRating
      .dropFirst()
      .sink { [weak self] newValue in
        guard let self else { return }
        appDelegate.storage.settings.user.isShowRating = newValue
        themeState.isShowRating = newValue
      }
      .store(in: &cancellables)

    settings.$isPlayerShuffleButtonEnabled
      .dropFirst()
      .sink { [weak self] newValue in
        guard let self else { return }
        appDelegate.storage.settings.user.isPlayerShuffleButtonEnabled = newValue
        themeState.isPlayerShuffleButtonEnabled = newValue
      }
      .store(in: &cancellables)

    settings.$isShowMusicPlayerSkipButtons
      .dropFirst()
      .sink { [weak self] newValue in
        guard let self else { return }
        appDelegate.storage.settings.user.isShowMusicPlayerSkipButtons = newValue
        themeState.isShowMusicPlayerSkipButtons = newValue
      }
      .store(in: &cancellables)

    settings.$isToolbarPlayerAutoCollapse
      .dropFirst()
      .sink { [weak self] newValue in
        guard let self else { return }
        guard appDelegate.storage.settings.user.isToolbarPlayerAutoCollapse != newValue else { return }
        appDelegate.switchToolbarCollapseMode(isToolbarPlayerAutoCollapse: newValue)
        themeState.isToolbarPlayerAutoCollapse = newValue
      }
      .store(in: &cancellables)

    settings.$isLyricsSmoothScrolling
      .dropFirst()
      .sink { [weak self] newValue in
        guard let self else { return }
        appDelegate.storage.settings.user.isLyricsSmoothScrolling = newValue
        themeState.isLyricsSmoothScrolling = newValue
      }
      .store(in: &cancellables)

    settings.$screenLockPreventionPreference
      .dropFirst()
      .sink { [weak self] newValue in
        guard let self else { return }
        appDelegate.storage.settings.user.screenLockPreventionPreference = newValue
        UIDevice.current.isBatteryMonitoringEnabled = (newValue == .onlyIfCharging)
        appDelegate.configureLockScreenPrevention()
      }
      .store(in: &cancellables)

    settings.$streamingMaxBitrateWifiPreference
      .dropFirst()
      .sink { [weak self] newValue in
        self?.appDelegate.storage.settings.user.streamingMaxBitrateWifiPreference = newValue
      }
      .store(in: &cancellables)

    settings.$streamingMaxBitrateCellularPreference
      .dropFirst()
      .sink { [weak self] newValue in
        self?.appDelegate.storage.settings.user.streamingMaxBitrateCellularPreference = newValue
      }
      .store(in: &cancellables)

    settings.$streamingFormatCellularPreference
      .dropFirst()
      .sink { [weak self] newValue in
        self?.appDelegate.storage.settings.user.streamingFormatCellularPreference = newValue
      }
      .store(in: &cancellables)

    settings.$streamingFormatWifiPreference
      .dropFirst()
      .sink { [weak self] newValue in
        self?.appDelegate.storage.settings.user.streamingFormatWifiPreference = newValue
      }
      .store(in: &cancellables)

    settings.$cacheTranscodingFormatPreference
      .dropFirst()
      .sink { [weak self] newValue in
        self?.appDelegate.storage.settings.user.cacheTranscodingFormatPreference = newValue
      }
      .store(in: &cancellables)

    settings.$isPlayerAutoCachePlayedItems
      .dropFirst()
      .sink { [weak self] newValue in
        self?.appDelegate.player.isAutoCachePlayedItems = newValue
      }
      .store(in: &cancellables)

    settings.$isPlaybackStartOnlyOnPlay
      .dropFirst()
      .sink { [weak self] newValue in
        self?.appDelegate.storage.settings.user.isPlaybackStartOnlyOnPlay = newValue
      }
      .store(in: &cancellables)

    settings.$isPlayerSongPlaybackResumeEnabled
      .dropFirst()
      .sink { [weak self] newValue in
        self?.appDelegate.storage.settings.user.isPlayerSongPlaybackResumeEnabled = newValue
      }
      .store(in: &cancellables)

    settings.$isAutoplayEnabled
      .dropFirst()
      .sink { [weak self] newValue in
        guard let self else { return }
        appDelegate.storage.settings.user.isAutoplayEnabled = newValue
        themeState.isAutoplayEnabled = newValue
      }
      .store(in: &cancellables)

    settings.$nonstopPlaybackMode
      .dropFirst()
      .sink { [weak self] newValue in
        guard let self else { return }
        UserDefaults.standard.set(newValue.rawValue, forKey: Self.nonstopPlaybackModeKey)
        themeState.nonstopPlaybackMode = newValue
      }
      .store(in: &cancellables)

    settings.$isReplayGainEnabled
      .dropFirst()
      .sink { [weak self] newValue in
        guard let self else { return }
        appDelegate.storage.settings.user.isReplayGainEnabled = newValue
        appDelegate.player.updateReplayGainEnabled(isEnabled: newValue)
      }
      .store(in: &cancellables)

    settings.$isEqualizerEnabled
      .dropFirst()
      .sink { [weak self] newValue in
        guard let self else { return }
        appDelegate.storage.settings.user.isEqualizerEnabled = newValue
        appDelegate.player.updateEqualizerEnabled(isEnabled: newValue)
      }
      .store(in: &cancellables)

    settings.$activeEqualizerSetting
      .dropFirst()
      .sink { [weak self] newValue in
        guard let self else { return }
        appDelegate.storage.settings.user.activeEqualizerSetting = newValue
        appDelegate.player.updateEqualizerSetting(eqSetting: newValue)
      }
      .store(in: &cancellables)

    settings.$equalizerSettings
      .dropFirst()
      .sink { [weak self] newValue in
        self?.appDelegate.storage.settings.user.equalizerSettings = newValue
      }
      .store(in: &cancellables)

    settings.$swipeActionSettings
      .dropFirst()
      .sink { [weak self] newValue in
        guard let self else { return }
        appDelegate.storage.settings.user.swipeActionSettings = newValue
        themeState.notifyEntityMutation()
      }
      .store(in: &cancellables)

    settings.$cacheSizeLimit
      .dropFirst()
      .sink { [weak self] newValue in
        self?.appDelegate.storage.settings.user.cacheLimit = newValue
      }
      .store(in: &cancellables)

    settings.$isHapticsEnabled
      .dropFirst()
      .sink { [weak self] newValue in
        guard let self else { return }
        appDelegate.storage.settings.user.isHapticsEnabled = newValue
        themeState.isHapticsEnabled = newValue
      }
      .store(in: &cancellables)

    settings.$isMiniPlayerAlwaysOnTop
      .dropFirst()
      .sink { [weak self] newValue in
        guard let self else { return }
        guard appDelegate.storage.settings.user.isMiniPlayerAlwaysOnTop != newValue else { return }
        appDelegate.storage.settings.user.isMiniPlayerAlwaysOnTop = newValue
        appDelegate.updateMiniPlayerAlwaysOnTop()
      }
      .store(in: &cancellables)

    settings.$appearanceMode
      .dropFirst()
      .sink { [weak self] newValue in
        guard let self else { return }
        appDelegate.storage.settings.user.appearanceMode = newValue
        appDelegate.setAppAppearanceMode(style: newValue)
        themeState.appearanceMode = newValue
      }
      .store(in: &cancellables)

    settings.$textSize
      .dropFirst()
      .sink { [weak self] newValue in
        guard let self else { return }
        guard appDelegate.storage.settings.user.textSize != newValue else { return }
        appDelegate.storage.settings.user.textSize = newValue
        appDelegate.applyTextSize()
      }
      .store(in: &cancellables)

    settings.$themePreference
      .dropFirst()
      .sink { [weak self] newValue in
        guard let self, let activeAccountInfo = settings.activeAccountInfo else { return }
        appDelegate.storage.settings.accounts.updateSetting(activeAccountInfo) { accountSettings in
          accountSettings.themePreference = newValue
        }
        themeState.themePreference = newValue
        themeState.accentColor = newValue.asSwiftUIColor
      }
      .store(in: &cancellables)

    settings.$isAutoCacheLatestSongs
      .dropFirst()
      .sink { [weak self] newValue in
        guard let self, let activeAccountInfo = settings.activeAccountInfo else { return }
        appDelegate.storage.settings.accounts.updateSetting(activeAccountInfo) { accountSettings in
          accountSettings.isAutoDownloadLatestSongsActive = newValue
        }
      }
      .store(in: &cancellables)

    settings.$isAutoCacheLatestPodcastEpisodes
      .dropFirst()
      .sink { [weak self] newValue in
        guard let self, let activeAccountInfo = settings.activeAccountInfo else { return }
        appDelegate.storage.settings.accounts.updateSetting(activeAccountInfo) { accountSettings in
          accountSettings.isAutoDownloadLatestPodcastEpisodesActive = newValue
        }
      }
      .store(in: &cancellables)

    settings.$isScrobbleStreamedItems
      .dropFirst()
      .sink { [weak self] newValue in
        guard let self, let activeAccountInfo = settings.activeAccountInfo else { return }
        appDelegate.storage.settings.accounts.updateSetting(activeAccountInfo) { accountSettings in
          accountSettings.isScrobbleStreamedItems = newValue
        }
      }
      .store(in: &cancellables)

    settings.$isShowRowFavoriteButton
      .dropFirst()
      .sink { [weak self] newValue in
        guard let self else { return }
        UserDefaults.standard.set(newValue, forKey: Self.showRowFavoriteButtonKey)
        themeState.isShowRowFavoriteButton = newValue
      }
      .store(in: &cancellables)

    settings.$isAlwaysShowSongArtwork
      .dropFirst()
      .sink { [weak self] newValue in
        guard let self else { return }
        UserDefaults.standard.set(newValue, forKey: Self.alwaysShowSongArtworkKey)
        themeState.isAlwaysShowSongArtwork = newValue
      }
      .store(in: &cancellables)

    settings.$isShowFullAudioQualityDetails
      .dropFirst()
      .sink { [weak self] newValue in
        guard let self else { return }
        UserDefaults.standard.set(newValue, forKey: Self.showFullAudioQualityDetailsKey)
        themeState.isShowFullAudioQualityDetails = newValue
      }
      .store(in: &cancellables)

    settings.$isShowLyricsButton
      .dropFirst()
      .sink { [weak self] newValue in
        guard let self else { return }
        UserDefaults.standard.set(newValue, forKey: Self.showLyricsButtonKey)
        themeState.isShowLyricsButton = newValue
      }
      .store(in: &cancellables)

    settings.$isShowSpeedControlInPlayer
      .dropFirst()
      .sink { [weak self] newValue in
        guard let self else { return }
        UserDefaults.standard.set(newValue, forKey: Self.showSpeedControlInPlayerKey)
        themeState.isShowSpeedControlInPlayer = newValue
      }
      .store(in: &cancellables)

    settings.$isShowMusicPodcastSwitcher
      .dropFirst()
      .sink { [weak self] newValue in
        guard let self else { return }
        UserDefaults.standard.set(newValue, forKey: Self.showMusicPodcastSwitcherKey)
        themeState.isShowMusicPodcastSwitcher = newValue
      }
      .store(in: &cancellables)

    settings.$isShowAudioVisualizer
      .dropFirst()
      .sink { [weak self] newValue in
        guard let self else { return }
        UserDefaults.standard.set(newValue, forKey: Self.showAudioVisualizerKey)
        themeState.isShowAudioVisualizer = newValue
      }
      .store(in: &cancellables)

    settings.$isShowAdvancedQueueActions
      .dropFirst()
      .sink { [weak self] newValue in
        guard let self else { return }
        UserDefaults.standard.set(newValue, forKey: Self.showAdvancedQueueActionsKey)
        themeState.isShowAdvancedQueueActions = newValue
      }
      .store(in: &cancellables)

    settings.$isShowDownloadedSearchScope
      .dropFirst()
      .sink { [weak self] newValue in
        guard let self else { return }
        UserDefaults.standard.set(newValue, forKey: Self.showDownloadedSearchScopeKey)
        themeState.isShowDownloadedSearchScope = newValue
      }
      .store(in: &cancellables)

    settings.$searchCategoryOrder
      .dropFirst()
      .sink { [weak self] newValue in
        guard let self else { return }
        Self.saveSearchCategoryOrder(newValue)
        themeState.searchCategoryOrder = newValue
      }
      .store(in: &cancellables)

    settings.$isGlobalButtonHapticsEnabled
      .dropFirst()
      .sink { [weak self] newValue in
        guard let self else { return }
        UserDefaults.standard.set(newValue, forKey: Self.globalButtonHapticsKey)
        themeState.isGlobalButtonHapticsEnabled = newValue
      }
      .store(in: &cancellables)

    settings.$homeShortcuts
      .dropFirst()
      .sink { [weak self] newValue in
        guard let self else { return }
        Self.saveHomeShortcuts(newValue)
        themeState.homeShortcuts = newValue
      }
      .store(in: &cancellables)

    settings.$playHistoryPolicy
      .dropFirst()
      .sink { [weak self] newValue in
        guard let self else { return }
        Self.savePlayHistoryPolicy(newValue)
        themeState.playHistoryPolicy = newValue
        PlayHistoryStore.shared.applyPolicy(newValue)
      }
      .store(in: &cancellables)

    settings.$miniPlayerProgressColorMode
      .dropFirst()
      .sink { [weak self] newValue in
        guard let self else { return }
        UserDefaults.standard.set(newValue.rawValue, forKey: Self.progressColorModeKey)
        themeState.miniPlayerProgressColorMode = newValue
      }
      .store(in: &cancellables)

    settings.$miniPlayerProgressCustomColor
      .dropFirst()
      .sink { [weak self] newValue in
        guard let self else { return }
        Self.saveProgressCustomColor(newValue)
        themeState.miniPlayerProgressCustomColor = newValue
      }
      .store(in: &cancellables)

    settings.$isListeningIntelligenceEnabled
      .dropFirst()
      .sink { [weak self] newValue in
        guard let self else { return }
        UserDefaults.standard.set(newValue, forKey: Self.listeningIntelligenceEnabledKey)
        themeState.isListeningIntelligenceEnabled = newValue
      }
      .store(in: &cancellables)

    settings.$isSmartShuffleEnabled
      .dropFirst()
      .sink { [weak self] newValue in
        guard let self else { return }
        UserDefaults.standard.set(newValue, forKey: Self.smartShuffleEnabledKey)
        themeState.isSmartShuffleEnabled = newValue
        if !newValue {
          AppDelegate.mainSceneDelegate?.coordinator?.playerState.disableSmartShuffleIfNeeded()
        }
      }
      .store(in: &cancellables)
  }

  func loadFromStorage() {
    let user = appDelegate.storage.settings.user
    settings.isOfflineMode = user.isOfflineMode
    settings.isShowDetailedInfo = user.isShowDetailedInfo
    settings.isShowSongDuration = user.isShowSongDuration
    settings.isShowAlbumDuration = user.isShowAlbumDuration
    settings.isShowArtistDuration = user.isShowArtistDuration
    settings.isShowRating = user.isShowRating
    settings.isPlayerShuffleButtonEnabled = user.isPlayerShuffleButtonEnabled
    settings.isShowMusicPlayerSkipButtons = user.isShowMusicPlayerSkipButtons
    settings.isToolbarPlayerAutoCollapse = user.isToolbarPlayerAutoCollapse
    settings.isLyricsSmoothScrolling = user.isLyricsSmoothScrolling
    settings.screenLockPreventionPreference = user.screenLockPreventionPreference
    settings.streamingMaxBitrateWifiPreference = user.streamingMaxBitrateWifiPreference
    settings.streamingMaxBitrateCellularPreference = user.streamingMaxBitrateCellularPreference
    settings.streamingFormatCellularPreference = user.streamingFormatCellularPreference
    settings.streamingFormatWifiPreference = user.streamingFormatWifiPreference
    settings.cacheTranscodingFormatPreference = user.cacheTranscodingFormatPreference
    settings.isPlayerAutoCachePlayedItems = appDelegate.player.isAutoCachePlayedItems
    settings.isPlaybackStartOnlyOnPlay = user.isPlaybackStartOnlyOnPlay
    settings.isPlayerSongPlaybackResumeEnabled = user.isPlayerSongPlaybackResumeEnabled
    settings.isAutoplayEnabled = user.isAutoplayEnabled
    settings.swipeActionSettings = user.swipeActionSettings
    settings.isReplayGainEnabled = user.isReplayGainEnabled
    settings.isEqualizerEnabled = user.isEqualizerEnabled
    settings.activeEqualizerSetting = user.activeEqualizerSetting
    settings.equalizerSettings = user.equalizerSettings
    settings.cacheSizeLimit = user.cacheLimit
    settings.isHapticsEnabled = user.isHapticsEnabled
    settings.isMiniPlayerAlwaysOnTop = user.isMiniPlayerAlwaysOnTop
    settings.appearanceMode = user.appearanceMode
    settings.textSize = user.textSize
    settings.isShowRowFavoriteButton = UserDefaults.standard.bool(forKey: Self.showRowFavoriteButtonKey)
    settings.isAlwaysShowSongArtwork = UserDefaults.standard.bool(forKey: Self.alwaysShowSongArtworkKey)
    settings.isShowFullAudioQualityDetails = UserDefaults.standard.bool(forKey: Self.showFullAudioQualityDetailsKey)
    settings.isShowLyricsButton = UserDefaults.standard.bool(forKey: Self.showLyricsButtonKey)
    settings.isShowSpeedControlInPlayer = UserDefaults.standard.bool(forKey: Self.showSpeedControlInPlayerKey)
    settings.isShowMusicPodcastSwitcher = UserDefaults.standard.bool(forKey: Self.showMusicPodcastSwitcherKey)
    settings.isShowAudioVisualizer = UserDefaults.standard.bool(forKey: Self.showAudioVisualizerKey)
    settings.isShowAdvancedQueueActions = UserDefaults.standard.bool(forKey: Self.showAdvancedQueueActionsKey)
    settings.isShowDownloadedSearchScope = UserDefaults.standard.bool(forKey: Self.showDownloadedSearchScopeKey)
    settings.searchCategoryOrder = Self.loadSearchCategoryOrder()
    settings.isGlobalButtonHapticsEnabled = UserDefaults.standard.object(forKey: Self.globalButtonHapticsKey) as? Bool ?? true
    settings.homeShortcuts = Self.loadHomeShortcuts()
    settings.playHistoryPolicy = Self.loadPlayHistoryPolicy()
    settings.miniPlayerProgressColorMode = Self.loadProgressColorMode()
    settings.miniPlayerProgressCustomColor = Self.loadProgressCustomColor()
    settings.isListeningIntelligenceEnabled = UserDefaults.standard.object(
      forKey: Self.listeningIntelligenceEnabledKey
    ) as? Bool ?? true
    settings.isSmartShuffleEnabled = UserDefaults.standard.object(
      forKey: Self.smartShuffleEnabledKey
    ) as? Bool ?? true
    if let rawMode = UserDefaults.standard.string(forKey: Self.nonstopPlaybackModeKey),
       let mode = NonstopPlaybackMode(rawValue: rawMode) {
      settings.nonstopPlaybackMode = mode
    } else {
      settings.nonstopPlaybackMode = .relatedSongs
    }

    refreshAccountSettings(accountInfo: appDelegate.storage.settings.accounts.active)
    themeState.refreshFromStorage()
  }

  func refreshAccountSettings(accountInfo: AccountInfo?) {
    settings.activeAccountInfo = accountInfo
    let read = appDelegate.storage.settings.accounts.getSetting(accountInfo).read
    settings.themePreference = read.themePreference
    settings.isAutoCacheLatestSongs = read.isAutoDownloadLatestSongsActive
    settings.isAutoCacheLatestPodcastEpisodes = read.isAutoDownloadLatestPodcastEpisodesActive
    settings.isScrobbleStreamedItems = read.isScrobbleStreamedItems
  }

  @objc
  private func handleOfflineModeChanged() {
    let offline = appDelegate.storage.settings.user.isOfflineMode
    if settings.isOfflineMode != offline {
      settings.isOfflineMode = offline
    }
    themeState.isOfflineMode = offline
    if !offline {
      RefreshCoordinator.shared.invalidateAll()
    }
  }

  @objc
  private func handleLibraryItemsChanged() {
    themeState.refreshFromStorage()
  }

  @objc
  private func handleDownloadFinished() {
    themeState.notifyEntityMutation()
  }
}

// MARK: - PlayHistoryEntry & PlayHistoryStore

struct PlayHistoryEntry: Identifiable, Codable, Equatable, Sendable {
  let id: UUID
  let songID: String
  let accountIdent: String
  let title: String
  let artistName: String
  let playedAt: Date

  init(
    id: UUID = UUID(),
    songID: String,
    accountIdent: String,
    title: String,
    artistName: String,
    playedAt: Date = Date()
  ) {
    self.id = id
    self.songID = songID
    self.accountIdent = accountIdent
    self.title = title
    self.artistName = artistName
    self.playedAt = playedAt
  }
}

@MainActor
@Observable
final class PlayHistoryStore {
  static let shared = PlayHistoryStore()

  private(set) var entries: [PlayHistoryEntry] = []
  private var lastRecordedSongID: String?
  private var lastRecordedDate: Date?

  private var fileURL: URL {
    let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
      ?? FileManager.default.temporaryDirectory
    try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
    return base.appendingPathComponent("reamperfy_play_history.json")
  }

  private init() {
    load()
    applyPolicy(AppSettingsBridge.loadPlayHistoryPolicy())
  }

  func record(song: Song) {
    let now = Date()
    if lastRecordedSongID == song.id,
       let lastDate = lastRecordedDate,
       now.timeIntervalSince(lastDate) < 3.0 {
      return
    }
    lastRecordedSongID = song.id
    lastRecordedDate = now

    let entry = PlayHistoryEntry(
      songID: song.id,
      accountIdent: song.account?.info.ident ?? "",
      title: song.title,
      artistName: song.creatorName,
      playedAt: now
    )
    entries.insert(entry, at: 0)
    prune(using: AppThemeState.shared?.playHistoryPolicy ?? AppSettingsBridge.loadPlayHistoryPolicy())
    save()
  }

  func applyPolicy(_ policy: PlayHistoryRetentionPolicy) {
    let before = entries.count
    prune(using: policy)
    if entries.count != before {
      save()
    }
  }

  func clear() {
    entries.removeAll()
    save()
  }

  private func prune(using policy: PlayHistoryRetentionPolicy) {
    switch policy.mode {
    case .unlimited:
      return
    case .songCount:
      let limit = max(policy.songCount, 1)
      if entries.count > limit {
        entries = Array(entries.prefix(limit))
      }
    case .duration:
      let value = max(policy.durationValue, 1)
      var components = DateComponents()
      switch policy.durationUnit {
      case .days: components.day = -value
      case .weeks: components.day = -(value * 7)
      case .months: components.month = -value
      }
      if let cutoff = Calendar.current.date(byAdding: components, to: Date()) {
        entries.removeAll { $0.playedAt < cutoff }
      }
    }
  }

  private func load() {
    guard let data = try? Data(contentsOf: fileURL),
          let decoded = try? JSONDecoder().decode([PlayHistoryEntry].self, from: data)
    else { return }
    entries = decoded
  }

  private func save() {
    let snapshot = entries
    let url = fileURL
    Task.detached(priority: .utility) {
      if let data = try? JSONEncoder().encode(snapshot) {
        try? data.write(to: url, options: .atomic)
      }
    }
  }
}
