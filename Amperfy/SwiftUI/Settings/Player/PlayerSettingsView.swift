//
//  PlayerSettingsView.swift
//  Amperfy
//
//  Created by Maximilian Bauer on 15.09.22.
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

// MARK: - PlayerSettingsView

struct PlayerSettingsView: View {
  enum Destination: Hashable {
    case playHistory
  }

  @EnvironmentObject
  private var settings: Settings

  private func updateBitrate(
    wifi: StreamingMaxBitratePreference? = nil,
    cellular: StreamingMaxBitratePreference? = nil
  ) {
    if let wifi = wifi {
      settings.streamingMaxBitrateWifiPreference = wifi
    }
    if let cellular = cellular {
      settings.streamingMaxBitrateCellularPreference = cellular
    }
    appDelegate.player.setStreamingMaxBitrates(
      to: StreamingMaxBitrates(
        wifi: settings.streamingMaxBitrateWifiPreference,
        cellular: settings.streamingMaxBitrateCellularPreference
      )
    )
  }

  private func updateFormatCell(_ format: StreamingFormatPreference) {
    settings.streamingFormatCellularPreference = format

    appDelegate.player.setStreamingTranscodings(to: StreamingTranscodings(
      wifi: settings.streamingFormatWifiPreference,
      cellular: settings.streamingFormatCellularPreference
    ))
  }

  private func updateFormatWifi(_ format: StreamingFormatPreference) {
    settings.streamingFormatWifiPreference = format

    appDelegate.player.setStreamingTranscodings(to: StreamingTranscodings(
      wifi: settings.streamingFormatWifiPreference,
      cellular: settings.streamingFormatCellularPreference
    ))
  }

  private func updateCacheFormat(_ format: CacheTranscodingFormatPreference) {
    settings.cacheTranscodingFormatPreference = format
  }

  var body: some View {
    ZStack {
      SettingsList {
        // ReplayGain Settings
        SettingsSection(
          content: {
            SettingsCheckBoxRow(
              title: "Enable ReplayGain",
              isOn: Binding(
                get: { settings.isReplayGainEnabled },
                set: { isEnabled in
                  settings.isReplayGainEnabled = isEnabled
                }
              )
            )
          },
          footer: "Automatically normalize track volume based on replay gain information for consistent loudness."
        )

        // General Settings
        SettingsSection(
          content: {
            SettingsCheckBoxRow(
              title: "Auto-cache played tracks and download upcoming ones",
              isOn: $settings.isPlayerAutoCachePlayedItems
            )
          },
          footer: "Played tracks (songs and podcast episodes) are cached automatically. The next \(PlayerDownloadPreparationHandler.preDownloadCount) tracks are downloaded in advance."
        )

        SettingsSection(
          content: {
            SettingsCheckBoxRow(
              title: "Song Playback Resume",
              isOn: $settings.isPlayerSongPlaybackResumeEnabled
            )
          },
          footer: "Keeps track of song progress so playback continues from the previously saved position."
        )

        SettingsSection(content: {
          SettingsCheckBoxRow(title: "Manual Playback", isOn: $settings.isPlaybackStartOnlyOnPlay)
        }, footer: "Enable to start playback only when the Play button is pressed.")

        SettingsSection(
          content: {
            SettingsCheckBoxRow(
              title: "Smart Shuffle",
              isOn: $settings.isSmartShuffleEnabled
            )
          },
          footer: "When enabled, tapping the Shuffle button a second time in the queue activates Smart Shuffle."
        )

        SettingsSection(
          content: {
            SettingsCheckBoxRow(
              title: "Nonstop Playback",
              isOn: $settings.isAutoplayEnabled
            )
            if settings.isAutoplayEnabled {
              SettingsRow(title: "Continue With") {
                Menu(settings.nonstopPlaybackMode.title) {
                  ForEach(NonstopPlaybackMode.allCases) { mode in
                    Button {
                      settings.nonstopPlaybackMode = mode
                    } label: {
                      if settings.nonstopPlaybackMode == mode {
                        Label(mode.title, systemImage: "checkmark")
                      } else {
                        Text(mode.title)
                      }
                    }
                  }
                }
              }
            }
          },
          footer: settings.isAutoplayEnabled
            ? settings.nonstopPlaybackMode.subtitle
            : "Automatically continue playing related songs or shuffled tracks from your library when a song or queue ends."
        )

        SettingsSection(
          content: {
            NavigationLink(value: Destination.playHistory) {
              SettingsRow(title: "Play History Retention") {
                SecondaryText(settings.playHistoryPolicy.summary)
              }
            }
          },
          footer: "Choose how many played songs or how many days, weeks, or months of listening history to keep on this device."
        )

        // Streaming Format Settings
        SettingsSection(
          content: {
            SettingsRow(title: "Cellular Streaming\nFormat (Transcoding)") {
              Menu(settings.streamingFormatCellularPreference.description) {
                ForEach(StreamingFormatPreference.allCases, id: \.self) { format in
                  Button(format.description) {
                    updateFormatCell(format)
                  }
                }
              }
            }
          },
          footer: "Select a transcoding format for streaming while using Cellular. Transcoding is recommended for better compatibility."
        )

        SettingsSection(
          content: {
            SettingsRow(title: "Cellular Streaming\nBitrate Limit") {
              Menu(settings.streamingMaxBitrateCellularPreference.description) {
                ForEach(StreamingMaxBitratePreference.allCases, id: \.self) { bitrate in
                  Button(bitrate.description) {
                    updateBitrate(cellular: bitrate)
                  }
                }
              }
            }
          },
          footer: "Set the maximum streaming bitrate for Cellular."
        )

        SettingsSection(
          content: {
            SettingsRow(title: "WiFi Streaming\nFormat (Transcoding)") {
              Menu(settings.streamingFormatWifiPreference.description) {
                ForEach(StreamingFormatPreference.allCases, id: \.self) { format in
                  Button(format.description) {
                    updateFormatWifi(format)
                  }
                }
              }
            }
          },
          footer: "Select a transcoding format for streaming while on WiFi. Transcoding is recommended for better compatibility."
        )
        // Streaming Bitrate Settings
        SettingsSection(
          content: {
            SettingsRow(title: "WiFi Streaming\nBitrate Limit") {
              Menu(settings.streamingMaxBitrateWifiPreference.description) {
                ForEach(StreamingMaxBitratePreference.allCases, id: \.self) { bitrate in
                  Button(bitrate.description) {
                    updateBitrate(wifi: bitrate)
                  }
                }
              }
            }
          },
          footer: "Set the maximum streaming bitrate for WiFi."
        )

        // Cache Format Settings
        SettingsSection(content: {
          SettingsRow(title: "Cache\nFormat (Transcoding)") {
            Menu(settings.cacheTranscodingFormatPreference.description) {
              ForEach(CacheTranscodingFormatPreference.allCases, id: \.self) { format in
                Button(format.description) {
                  updateCacheFormat(format)
                }
              }
            }
          }
        }, footer: """
        Select a transcoding format for cached songs. Changes will not apply to already downloaded songs; clear cache and redownload if needed.
        \(
          appDelegate.storage.settings.accounts.getSetting(settings.activeAccountInfo).read
            .loginCredentials?.backendApi
            .asServerApiType == .ampache ? "" :
            """
            For 'raw', Amperfy uses the Subsonic API's 'download' action, which skips transcoding. Other formats use the 'stream' action, which requires proper server configuration for transcoding.
            """
        )
        """)
      }
    }
    .navigationTitle("Player & Stream")
    .navigationBarTitleDisplayMode(.inline)
    .navigationDestination(for: Destination.self) { destination in
      switch destination {
      case .playHistory:
        PlayHistorySettingsView()
      }
    }
    .onAppear {
      appDelegate.userStatistics.visited(.settingsPlayer)
    }
  }
}

// MARK: - PlayHistorySettingsView

struct PlayHistorySettingsView: View {
  @EnvironmentObject
  private var settings: Settings
  @Environment(PlayerState.self)
  private var playerState

  @State
  private var customCountText = ""
  @State
  private var customDurationText = ""
  @State
  private var isShowingClearAlert = false

  private let songPresets = [50, 100, 250, 500, 1000]

  private var historyStore: PlayHistoryStore {
    PlayHistoryStore.shared
  }

  var body: some View {
    Form {
      Section {
        Picker("Retention Mode", selection: $settings.playHistoryPolicy.mode) {
          ForEach(PlayHistoryRetentionMode.allCases) { mode in
            Text(mode.title).tag(mode)
          }
        }
        .pickerStyle(.segmented)
      } header: {
        Text("Keep Play History By")
      }

      if settings.playHistoryPolicy.mode == .songCount {
        Section {
          ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
              ForEach(songPresets, id: \.self) { preset in
                let isSelected = settings.playHistoryPolicy.songCount == preset
                Button("\(preset.formatted())") {
                  settings.playHistoryPolicy.songCount = preset
                  customCountText = "\(preset)"
                }
                .font(.subheadline.weight(.semibold).monospacedDigit())
                .foregroundStyle(isSelected ? Color.white : Color.primary)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(
                  isSelected ? Color.accentColor : Color(.tertiarySystemFill),
                  in: Capsule()
                )
                .buttonStyle(.plain)
              }
            }
            .padding(.vertical, 4)
          }

          HStack {
            Text("Custom Songs")
            Spacer()
            TextField("Songs", text: $customCountText)
              .keyboardType(.numberPad)
              .multilineTextAlignment(.trailing)
              .frame(width: 96)
              .onChange(of: customCountText) { _, newValue in
                let digits = newValue.filter(\.isNumber)
                if digits != newValue {
                  customCountText = digits
                }
                if let parsed = Int(digits), parsed > 0 {
                  settings.playHistoryPolicy.songCount = min(parsed, 100_000)
                }
              }
          }
        } header: {
          Text("Song Limit")
        } footer: {
          Text("Keeps the last \(settings.playHistoryPolicy.songCount.formatted()) songs you played.")
        }
      } else if settings.playHistoryPolicy.mode == .duration {
        Section {
          HStack {
            Text("Keep For")
            Spacer()
            TextField("Amount", text: $customDurationText)
              .keyboardType(.numberPad)
              .multilineTextAlignment(.trailing)
              .frame(width: 72)
              .onChange(of: customDurationText) { _, newValue in
                let digits = newValue.filter(\.isNumber)
                if digits != newValue {
                  customDurationText = digits
                }
                if let parsed = Int(digits), parsed > 0 {
                  settings.playHistoryPolicy.durationValue = min(parsed, 999)
                }
              }

            Picker("Unit", selection: $settings.playHistoryPolicy.durationUnit) {
              ForEach(PlayHistoryDurationUnit.allCases) { unit in
                Text(unit.title).tag(unit)
              }
            }
            .labelsHidden()
          }
        } header: {
          Text("Time Window")
        } footer: {
          Text("Automatically removes history older than \(settings.playHistoryPolicy.summary).")
        }
      } else {
        Section {
          Text("All played songs are kept indefinitely on this device.")
            .font(.subheadline)
            .foregroundStyle(.secondary)
        }
      }

      Section {
        HStack {
          Text("Stored Entries")
          Spacer()
          Text(historyStore.entries.count.formatted())
            .foregroundStyle(.secondary)
            .monospacedDigit()
        }

        if !historyStore.entries.isEmpty {
          Button("Clear Play History", role: .destructive) {
            isShowingClearAlert = true
          }
        }
      } header: {
        Text("Storage")
      }

      if !historyStore.entries.isEmpty {
        Section("Recent History") {
          ForEach(historyStore.entries.prefix(50)) { entry in
            Button {
              playEntry(entry)
            } label: {
              HStack {
                VStack(alignment: .leading, spacing: 2) {
                  Text(entry.title)
                    .font(.body)
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                  Text(entry.artistName)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                }
                Spacer(minLength: 8)
                Text(entry.playedAt, style: .relative)
                  .font(.caption2)
                  .foregroundStyle(.tertiary)
              }
            }
          }
        }
      }
    }
    .navigationTitle("Play History")
    .navigationBarTitleDisplayMode(.inline)
    .onAppear {
      customCountText = "\(settings.playHistoryPolicy.songCount)"
      customDurationText = "\(settings.playHistoryPolicy.durationValue)"
    }
    .alert("Clear Play History?", isPresented: $isShowingClearAlert) {
      Button("Clear", role: .destructive) {
        historyStore.clear()
      }
      Button("Cancel", role: .cancel) {}
    } message: {
      Text("This removes all saved play history entries from this device.")
    }
  }

  private func playEntry(_ entry: PlayHistoryEntry) {
    guard let accountInfo = settings.activeAccountInfo else { return }
    let account = appDelegate.storage.main.library.getAccount(info: accountInfo)
    if let song = appDelegate.storage.main.library.getSong(for: account, id: entry.songID) {
      EntityActionCoordinator.play(container: song, playerState: playerState)
    }
  }
}

// MARK: - PlayerSettingsView_Previews

struct PlayerSettingsView_Previews: PreviewProvider {
  @State
  static var settings = Settings()

  static var previews: some View {
    PlayerSettingsView().environmentObject(settings)
  }
}
