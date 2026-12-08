//
//  ObservableSettings.swift
//  Amperfy
//
//  Created by Maximilian Bauer on 20.09.22.
//  Copyright (c) 2022 Maximilian Bauer. All rights reserved.
//
//  This program is free software: you can redistribute it and/or modify
//  it under the terms of the GNU General Public License as published by
//  the Free Software Foundation, either version 3 of the License, or
//  (at your option) any later version.
//
//  This program is distributed in the hope that it will be useful,
//  but WITHOUT ANY WARRANTY; without even the implied warranty of
//  MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
//  GNU General Public License for more details.
//
//  You should have received a copy of the GNU General Public License
//  along with this program.  If not, see <http://www.gnu.org/licenses/>.
//

import AmperfyKit
import SwiftUI

enum NonstopPlaybackMode: String, CaseIterable, Identifiable, Sendable {
  case smartAffinity
  case relatedSongs
  case wholeLibrary

  var id: String { rawValue }

  var title: String {
    switch self {
    case .smartAffinity: "Smart Affinity"
    case .relatedSongs: "Related Songs"
    case .wholeLibrary: "Whole Library"
    }
  }

  var subtitle: String {
    switch self {
    case .smartAffinity:
      "Queues songs you're likeliest to keep playing based on your on-device retention and transition patterns."
    case .relatedSongs:
      "Queue similar tracks when a song or queue ends."
    case .wholeLibrary:
      "Shuffle songs from your entire library nonstop."
    }
  }
}

enum SearchCategory: String, CaseIterable, Identifiable, Codable, Sendable {
  case songs
  case playlists
  case albums
  case artists

  var id: String { rawValue }

  var title: String {
    switch self {
    case .songs: "Songs"
    case .playlists: "Playlists"
    case .albums: "Albums"
    case .artists: "Artists"
    }
  }

  var systemImage: String {
    switch self {
    case .songs: "music.note"
    case .playlists: "music.note.list"
    case .albums: "square.stack"
    case .artists: "music.mic"
    }
  }

  static let defaultOrder: [SearchCategory] = [.songs, .playlists, .albums, .artists]
}

enum PlayHistoryRetentionMode: String, CaseIterable, Identifiable, Codable, Sendable {
  case songCount
  case duration
  case unlimited

  var id: String { rawValue }

  var title: String {
    switch self {
    case .songCount: "Number of Songs"
    case .duration: "Time Period"
    case .unlimited: "Keep Forever"
    }
  }
}

enum PlayHistoryDurationUnit: String, CaseIterable, Identifiable, Codable, Sendable {
  case days
  case weeks
  case months

  var id: String { rawValue }

  var title: String {
    switch self {
    case .days: "Days"
    case .weeks: "Weeks"
    case .months: "Months"
    }
  }

  func singularOrPlural(_ value: Int) -> String {
    switch self {
    case .days: value == 1 ? "day" : "days"
    case .weeks: value == 1 ? "week" : "weeks"
    case .months: value == 1 ? "month" : "months"
    }
  }
}

struct PlayHistoryRetentionPolicy: Equatable, Codable, Sendable {
  var mode: PlayHistoryRetentionMode = .songCount
  var songCount: Int = 250
  var durationValue: Int = 30
  var durationUnit: PlayHistoryDurationUnit = .days

  var summary: String {
    switch mode {
    case .songCount:
      return "\(songCount.formatted()) songs"
    case .duration:
      return "\(durationValue) \(durationUnit.singularOrPlural(durationValue))"
    case .unlimited:
      return "Unlimited"
    }
  }
}

enum MiniPlayerProgressColorMode: String, CaseIterable, Identifiable, Codable, Sendable {
  case albumColor
  case accent
  case white
  case custom

  var id: String { rawValue }

  var title: String {
    switch self {
    case .albumColor: "Album Color"
    case .accent: "App Accent"
    case .white: "White"
    case .custom: "Custom Color"
    }
  }
}

final class Settings: ObservableObject {
  @Published
  var isOfflineMode = false
  @Published
  var isShowDetailedInfo = false
  @Published
  var isShowSongDuration = false
  @Published
  var isShowAlbumDuration = false
  @Published
  var isShowArtistDuration = false
  @Published
  var isShowRating = false
  @Published
  var isPlayerShuffleButtonEnabled = true
  @Published
  var screenLockPreventionPreference: ScreenLockPreventionPreference = .defaultValue
  @Published
  var streamingMaxBitrateWifiPreference: StreamingMaxBitratePreference = .defaultValue
  @Published
  var streamingMaxBitrateCellularPreference: StreamingMaxBitratePreference =
    .defaultValue
  @Published
  var streamingFormatCellularPreference: StreamingFormatPreference = .defaultValue
  @Published
  var streamingFormatWifiPreference: StreamingFormatPreference = .defaultValue
  @Published
  var cacheTranscodingFormatPreference: CacheTranscodingFormatPreference = .defaultValue
  @Published
  var isAutoCacheLatestSongs = false
  @Published
  var isAutoCacheLatestPodcastEpisodes = false
  @Published
  var isPlayerAutoCachePlayedItems = false
  @Published
  var isScrobbleStreamedItems = false
  @Published
  var isPlaybackStartOnlyOnPlay = false
  @Published
  var isPlayerSongPlaybackResumeEnabled = false
  @Published
  var isShowMusicPlayerSkipButtons = false
  @Published
  var isToolbarPlayerAutoCollapse = true
  @Published
  var isLyricsSmoothScrolling = true
  @Published
  var swipeActionSettings = SwipeActionSettings(leading: [], trailing: [])
  @Published
  var cacheSizeLimit: Int = 0 // limit in byte
  @Published
  var isHapticsEnabled = true

  @Published
  var activeAccountInfo: AccountInfo?
  @Published
  var themePreference: ThemePreference = .defaultValue
  @Published
  var appearanceMode: UIUserInterfaceStyle = .unspecified
  @Published
  var textSize: UIContentSizeCategory?

  @Published
  var isEqualizerEnabled = false
  @Published
  var activeEqualizerSetting: EqualizerSetting = .off
  @Published
  var equalizerSettings: [EqualizerSetting] = []

  @Published
  var isReplayGainEnabled = true

  @Published
  var isMiniPlayerAlwaysOnTop = false

  @Published
  var isAutoplayEnabled = false
  @Published
  var nonstopPlaybackMode: NonstopPlaybackMode = .relatedSongs

  @Published
  var isShowRowFavoriteButton = false
  @Published
  var isAlwaysShowSongArtwork = false
  @Published
  var isShowFullAudioQualityDetails = false
  @Published
  var isShowLyricsButton = false
  @Published
  var isShowSpeedControlInPlayer = false
  @Published
  var isShowMusicPodcastSwitcher = false
  @Published
  var isShowAudioVisualizer = false
  @Published
  var isShowAdvancedQueueActions = false
  @Published
  var isShowDownloadedSearchScope = false
  @Published
  var searchCategoryOrder: [SearchCategory] = SearchCategory.defaultOrder
  @Published
  var isGlobalButtonHapticsEnabled = true
  @Published
  var homeShortcuts: [LibraryDisplayType] = [.songs]
  @Published
  var playHistoryPolicy = PlayHistoryRetentionPolicy()
  @Published
  var miniPlayerProgressColorMode: MiniPlayerProgressColorMode = .accent
  @Published
  var miniPlayerProgressCustomColor: Color = .blue
  @Published
  var isListeningIntelligenceEnabled = true
}
