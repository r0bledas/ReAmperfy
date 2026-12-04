//
//  EntityContextMenu.swift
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

// MARK: - EntityMenuContent

struct EntityMenuContent: View {
  let container: PlayableContainable
  var customPlayContext: PlayContext?

  @Environment(AppCoordinator.self)
  private var coordinator
  @Environment(PlayerState.self)
  private var playerState
  @Environment(AppThemeState.self)
  private var themeState

  private var isOnline: Bool {
    !themeState.isOfflineMode
  }

  private var canPlay: Bool {
    isOnline || container.playables.hasCachedItems
  }

  private var song: Song? {
    (container as? AbstractPlayable)?.asSong
  }

  private var episode: PodcastEpisode? {
    (container as? AbstractPlayable)?.asPodcastEpisode
  }

  private var radio: Radio? {
    (container as? AbstractPlayable)?.asRadio
  }

  var body: some View {
    Group {
      // Play / Shuffle / Instant Mix
      if canPlay {
        Button {
          EntityActionCoordinator.play(
            container: container,
            customContext: customPlayContext,
            playerState: playerState
          )
        } label: {
          Label("Play", systemImage: "play.fill")
        }

        if themeState.isPlayerShuffleButtonEnabled, container.playContextType == .music, radio == nil {
          Button {
            EntityActionCoordinator.playShuffled(
              container: container,
              customContext: customPlayContext,
              playerState: playerState
            )
          } label: {
            Label("Play Shuffled", systemImage: "shuffle")
          }
        }
      }

      if let song, isOnline {
        Button {
          Task {
            await EntityActionCoordinator.instantMix(song: song, playerState: playerState)
          }
        } label: {
          Label("Instant Mix", systemImage: "sparkles")
        }
      }

      // Queue Actions
      if canPlay {
        Divider()
        if container.playContextType == .music {
          if themeState.isShowAdvancedQueueActions {
            Button {
              EntityActionCoordinator.insertUserQueue(container: container, playerState: playerState)
            } label: {
              Label("Play Next", systemImage: "text.insert")
            }
          }
          Button {
            EntityActionCoordinator.appendUserQueue(container: container, playerState: playerState)
          } label: {
            Label("Add to Queue", systemImage: "text.append")
          }
        } else {
          if themeState.isShowAdvancedQueueActions {
            Button {
              EntityActionCoordinator.insertPodcastQueue(container: container, playerState: playerState)
            } label: {
              Label("Play Episode Next", systemImage: "text.insert")
            }
          }
          Button {
            EntityActionCoordinator.appendPodcastQueue(container: container, playerState: playerState)
          } label: {
            Label("Add to Podcast Queue", systemImage: "text.append")
          }
        }
      }

      // Navigation & Details
      Divider()
      if let song {
        if let album = song.album {
          Button {
            coordinator.navigate(to: .album(album.managedObject.objectID, scrollToSongID: song.managedObject.objectID))
          } label: {
            Label("Go to Album", systemImage: "square.stack")
          }
        }
        if let artist = song.artist {
          Button {
            coordinator.navigate(to: .artist(artist.managedObject.objectID))
          } label: {
            Label("Go to Artist", systemImage: "music.mic")
          }
        }
        if themeState.isShowLyricsButton, isOnline || song.lyricsRelFilePath != nil {
          Button {
            coordinator.openLyrics(for: song)
          } label: {
            Label("Show Lyrics", systemImage: "quote.bubble")
          }
        }
      } else if let album = container as? Album, let artist = album.artist {
        Button {
          coordinator.navigate(to: .artist(artist.managedObject.objectID))
        } label: {
          Label("Go to Artist", systemImage: "music.mic")
        }
      } else if let episode {
        if let podcast = episode.podcast {
          Button {
            coordinator.navigate(to: .podcast(podcast.managedObject.objectID, scrollToEpisodeID: episode.managedObject.objectID))
          } label: {
            Label("Go to Podcast", systemImage: "mic.fill")
          }
        }
        Button {
          coordinator.openEpisodeDetail(episode)
        } label: {
          Label("Episode Details", systemImage: "info.circle")
        }
      }

      // Favorite & Rating
      if isOnline, (container.isFavoritable || container.isRateable) {
        Divider()
        if container.isFavoritable {
          Button {
            Task {
              await EntityActionCoordinator.toggleFavorite(container: container)
            }
          } label: {
            Label(
              container.isFavorite ? "Unfavorite" : "Favorite",
              systemImage: container.isFavorite ? "heart.slash" : "heart"
            )
          }
        }
        if container.isRateable {
          Menu {
            ForEach(0 ... 5, id: \.self) { stars in
              Button {
                Task {
                  await EntityActionCoordinator.setRating(container: container, rating: stars)
                }
              } label: {
                if stars == 0 {
                  Text("Clear Rating")
                } else {
                  Text(String(repeating: "★", count: stars))
                }
              }
            }
          } label: {
            Label("Rate", systemImage: "star")
          }
        }
      }

      // Playlist & Downloads
      Divider()
      if isOnline, container.playContextType == .music, radio == nil {
        let songsToAdd = container.playables.compactMap { $0.asSong }
        if !songsToAdd.isEmpty {
          Button {
            coordinator.openPlaylistPicker(for: songsToAdd)
          } label: {
            Label("Add to Playlist", systemImage: "text.badge.plus")
          }
        }
      }

      if isOnline, container.isDownloadAvailable, !container.playables.isCachedCompletely {
        Button {
          EntityActionCoordinator.requestDownload(container: container, coordinator: coordinator)
        } label: {
          Label("Download", systemImage: "arrow.down.circle")
        }
      }

      if let playable = container as? AbstractPlayable,
         !playable.isRadio,
         playable.isCached || isOnline {
        Button {
          EntityActionCoordinator.share(playable: playable)
        } label: {
          Label("Share", systemImage: "square.and.arrow.up")
        }
      }

      if container.playables.hasCachedItems {
        Button(role: .destructive) {
          EntityActionCoordinator.removeCache(container: container)
        } label: {
          Label("Remove Download", systemImage: "trash")
        }
      }

      if let episode, episode.podcastStatus != .deleted, isOnline {
        Button(role: .destructive) {
          Task {
            await EntityActionCoordinator.deletePodcastEpisodeOnServer(episode)
          }
        } label: {
          Label("Delete Episode on Server", systemImage: "trash.fill")
        }
      }

      if let radio, let siteURL = radio.siteURL {
        Link(destination: siteURL) {
          Label("Open Station Website", systemImage: "safari")
        }
      }

      Divider()
      Button {
        coordinator.openInfo(for: container)
      } label: {
        Label("Info", systemImage: "info.circle")
      }

      if themeState.isShowDetailedInfo {
        Button {
          EntityActionCoordinator.copyID(container)
        } label: {
          Label("Copy ID", systemImage: "doc.on.doc")
        }
      }
    }
  }
}

// MARK: - EntityContextMenuModifier

struct EntityContextMenuModifier: ViewModifier {
  let container: PlayableContainable
  var customPlayContext: PlayContext?

  func body(content: Content) -> some View {
    content.contextMenu {
      EntityMenuContent(container: container, customPlayContext: customPlayContext)
    }
  }
}

extension View {
  func entityContextMenu(
    for container: PlayableContainable,
    playContext: PlayContext? = nil
  )
    -> some View {
    modifier(EntityContextMenuModifier(container: container, customPlayContext: playContext))
  }
}
