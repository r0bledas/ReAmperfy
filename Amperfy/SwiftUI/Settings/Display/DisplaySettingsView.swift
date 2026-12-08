//
//  DisplaySettingsView.swift
//  Amperfy
//
//  Created by Maximilian Bauer on 30.12.23.
//  Copyright (c) 2023 Maximilian Bauer. All rights reserved.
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

// MARK: - DisplaySettingsView

struct DisplaySettingsView: View {
  enum Destination: Hashable {
    case searchOrder
  }

  @EnvironmentObject
  private var settings: Settings

  func setAppearanceMode(style: UIUserInterfaceStyle) {
    settings.appearanceMode = style
    appDelegate.setAppAppearanceMode(style: style)
  }

  var body: some View {
    ZStack {
      SettingsList {
        SettingsSection {
          SettingsRow(title: "Appearance") {
            Menu(
              settings.appearanceMode == .unspecified ? "System" :
                (settings.appearanceMode == .light ? "Light" : "Dark")
            ) {
              Button("System") {
                setAppearanceMode(style: .unspecified)
              }
              Button("Light") {
                setAppearanceMode(style: .light)
              }
              Button("Dark") {
                setAppearanceMode(style: .dark)
              }
            }
          }
        }

        // Mac Catalyst compiles alternate icons but doesn't support switching them
        // in our tests, so only show the picker when the system allows it.
        if UIApplication.shared.supportsAlternateIcons {
          AppIconSettingsSection()
        }

        #if !targetEnvironment(macCatalyst)
          SettingsSection(
            content: {
              SettingsCheckBoxRow(title: "Haptic Feedback", isOn: $settings.isHapticsEnabled)
              if settings.isHapticsEnabled {
                SettingsCheckBoxRow(
                  title: "Haptic Feedback on Every Tap",
                  isOn: $settings.isGlobalButtonHapticsEnabled
                )
              }
            },
            footer:
            "Provide subtle tactile haptic feedback across buttons and controls throughout the app."
          )
        #endif

        TextSizeSettingsSection()

        #if targetEnvironment(macCatalyst)
          SettingsSection(
            content: {
              SettingsCheckBoxRow(
                title: "Mini Player Always on Top",
                isOn: $settings.isMiniPlayerAlwaysOnTop
              )
            },
            footer:
            "Keep the mini player window floating above all other windows."
          )
        #endif

        SettingsSection(
          content: {
            SettingsCheckBoxRow(
              title: "Music Player Skip Buttons",
              isOn: $settings.isShowMusicPlayerSkipButtons
            )
          },
          footer:
          "Add skip forward and skip backward buttons to the music player, along with the previous/next buttons."
        )

        if let activeAccountInfo = settings.activeAccountInfo,
           let credentials = appDelegate.storage.settings.accounts.getSetting(activeAccountInfo)
           .read.loginCredentials,
           credentials.backendApi.asServerApiType != .ampache {
          SettingsSection(
            content: {
              SettingsCheckBoxRow(
                title: "Lyrics Smooth Scrolling",
                isOn: $settings.isLyricsSmoothScrolling
              )
            },
            footer:
            "Lyrics are smoothly scrolled to next line. Deactivating will result in jumping from line to line."
          )
        }

        SettingsSection(
          content: {
            SettingsCheckBoxRow(
              title: "Detailed Information",
              isOn: $settings.isShowDetailedInfo
            )
          },
          footer:
          "Display detailed information (bitrate, ID) and button \"Copy ID to Clipboard\"."
        )

        SettingsSection(
          content: {
            SettingsCheckBoxRow(title: "Song Duration", isOn: $settings.isShowSongDuration)
          },
          footer:
          "Display song duration in table rows."
        )

        SettingsSection(
          content: {
            SettingsCheckBoxRow(title: "Album Duration", isOn: $settings.isShowAlbumDuration)
          },
          footer:
          "Display album duration in table rows."
        )

        SettingsSection(
          content: {
            SettingsCheckBoxRow(title: "Artist Duration", isOn: $settings.isShowArtistDuration)
          },
          footer:
          "Display artist duration in table rows."
        )

        SettingsSection(
          content: {
            SettingsCheckBoxRow(title: "Show Star Rating", isOn: $settings.isShowRating)
          },
          footer:
          "Display star rating in song cells and the currently playing view."
        )

        SettingsSection(
          content: {
            SettingsCheckBoxRow(
              title: "Show Like Button in Lists",
              isOn: $settings.isShowRowFavoriteButton
            )
          },
          footer:
          "Display a quick Like button next to the options menu on songs and albums."
        )

        SettingsSection(
          content: {
            SettingsCheckBoxRow(
              title: "Always Show Song Artwork",
              isOn: $settings.isAlwaysShowSongArtwork
            )
          },
          footer:
          "Always display artwork on each song row, including inside albums. Currently playing songs darken the artwork slightly and show the animated playing indicator."
        )

        SettingsSection(
          content: {
            SettingsCheckBoxRow(
              title: "Detailed Audio Quality Badge",
              isOn: $settings.isShowFullAudioQualityDetails
            )
            SettingsCheckBoxRow(
              title: "Show Lyrics",
              isOn: $settings.isShowLyricsButton
            )
            SettingsCheckBoxRow(
              title: "Show Speed Control in Player",
              isOn: $settings.isShowSpeedControlInPlayer
            )
            SettingsCheckBoxRow(
              title: "Show Music / Podcast Switcher",
              isOn: $settings.isShowMusicPodcastSwitcher
            )
            SettingsCheckBoxRow(
              title: "Show Audio Visualizer",
              isOn: $settings.isShowAudioVisualizer
            )
            SettingsRow(title: "Progress Bar Color") {
              Menu(settings.miniPlayerProgressColorMode.title) {
                ForEach(MiniPlayerProgressColorMode.allCases) { mode in
                  Button {
                    settings.miniPlayerProgressColorMode = mode
                  } label: {
                    if settings.miniPlayerProgressColorMode == mode {
                      Label(mode.title, systemImage: "checkmark")
                    } else {
                      Text(mode.title)
                    }
                  }
                }
              }
            }
            if settings.miniPlayerProgressColorMode == .custom {
              ColorPicker(
                "Custom Progress Color",
                selection: $settings.miniPlayerProgressCustomColor,
                supportsOpacity: false
              )
            }
          },
          footer: "Customize which controls, progress bar colors, and audio details appear in the player.",
          header: "Now Playing"
        )

        SettingsSection(
          content: {
            SettingsCheckBoxRow(
              title: "Advanced Queue Actions",
              isOn: $settings.isShowAdvancedQueueActions
            )
          },
          footer: "When off, swiping any song simply adds it to your queue. Enable to use separate User/Context queue actions and custom swipe settings.",
          header: "Queue"
        )

        SettingsSection(
          content: {
            NavigationLink(value: Destination.searchOrder) {
              SettingsRow(title: "Search Results Order") {
                SecondaryText(settings.searchCategoryOrder.map(\.title).joined(separator: " › "))
              }
            }
            SettingsCheckBoxRow(
              title: "Show Downloaded Filter in Search",
              isOn: $settings.isShowDownloadedSearchScope
            )
          },
          footer: "Choose the order of categories in Search results and whether to show the Downloaded filter.",
          header: "Search"
        )

        SettingsSection(
          content: {
            SettingsCheckBoxRow(
              title: "Disable Player Shuffle Button",
              isOn: Binding<Bool>(
                get: { !settings.isPlayerShuffleButtonEnabled },
                set: {
                  settings.isPlayerShuffleButtonEnabled = !$0
                  UIMenuSystem.main.setNeedsRebuild()
                }
              )
            )
          },
          footer:
          "The player shuffle button is displayed but non-interactive."
        )

        #if !targetEnvironment(macCatalyst)
          SettingsSection(
            content: {
              SettingsCheckBoxRow(
                title: "Collapse Toolbar Player",
                isOn: $settings.isToolbarPlayerAutoCollapse
              )
            },
            footer:
            "Collapse the toolbar player into a compact view when scrolling"
          )
        #endif
      }
    }
    .navigationTitle("Display")
    .navigationBarTitleDisplayMode(.inline)
    .navigationDestination(for: Destination.self) { destination in
      switch destination {
      case .searchOrder:
        SearchCategoryOrderSettingsView()
      }
    }
  }
}

// MARK: - SearchCategoryOrderSettingsView

struct SearchCategoryOrderSettingsView: View {
  @EnvironmentObject
  private var settings: Settings

  var body: some View {
    List {
      Section {
        ForEach(settings.searchCategoryOrder) { category in
          Label(category.title, systemImage: category.systemImage)
        }
        .onMove { from, to in
          settings.searchCategoryOrder.move(fromOffsets: from, toOffset: to)
        }
      } footer: {
        Text("Drag to reorder how categories appear when viewing All results in Search.")
      }

      Section {
        Button("Reset to Default (Songs › Playlists › Albums › Artists)") {
          settings.searchCategoryOrder = SearchCategory.defaultOrder
        }
      }
    }
    .environment(\.editMode, .constant(.active))
    .navigationTitle("Search Order")
    .navigationBarTitleDisplayMode(.inline)
  }
}

// MARK: - DisplaySettingsView_Previews

struct DisplaySettingsView_Previews: PreviewProvider {
  @State
  static var settings = Settings()

  static var previews: some View {
    DisplaySettingsView().environmentObject(settings)
  }
}
