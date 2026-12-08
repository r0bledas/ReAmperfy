//
//  EntityActionCoordinator.swift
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
import Foundation
import UIKit

@MainActor
enum EntityActionCoordinator {
  static func filteredPlayables(for container: PlayableContainable) -> [AbstractPlayable] {
    let isOffline = AmperKit.shared.storage.settings.user.isOfflineMode
    let playables = container.playables.filterCached(dependigOn: isOffline)
    switch container.playContextType {
    case .music:
      return playables.filter {
        $0.asSong?.isAvailableToUser() ?? $0.asRadio?.isAvailableToUser() ?? false
      }
    case .podcast:
      return playables
    }
  }

  static func play(
    container: PlayableContainable,
    customContext: PlayContext? = nil,
    playerState: PlayerState
  ) {
    playerState.setDeferredQueueFiller(nil)
    if let customContext {
      playerState.play(context: customContext)
    } else {
      let playables = filteredPlayables(for: container)
      guard !playables.isEmpty else { return }
      if playables.count == 1,
         let song = playables.first?.asSong,
         AmperKit.shared.storage.settings.user.isAutoplayEnabled {
        let mode = AppThemeState.shared?.nonstopPlaybackMode ?? .relatedSongs
        let contextTitle: String = {
          switch mode {
          case .smartAffinity: return "Smart Shuffle"
          case .wholeLibrary: return "Library Shuffle"
          case .relatedSongs: return container.name
          }
        }()
        // Start the tapped song immediately on frame 0 (zero pre-play database scan)
        playerState.play(context: PlayContext(name: contextTitle, playables: [song]))
        Task { @MainActor in
          try? await Task.sleep(for: .milliseconds(420))
          guard playerState.currentlyPlaying?.asSong == song else { return }
          await appendNonstopContinuation(for: song, mode: mode, playerState: playerState)
        }
      } else if playables.count > 4 {
        let initialBatchSize = 4
        let windowSize = 32
        let firstBatch = Array(playables.prefix(initialBatchSize))
        let seed = firstBatch.first
        playerState.play(context: PlayContext(name: container.name, playables: firstBatch))
        Task { @MainActor in
          try? await Task.sleep(for: .milliseconds(350))
          guard playerState.currentlyPlaying == seed else { return }
          let secondEnd = min(windowSize, playables.count)
          let nextChunk = Array(playables[initialBatchSize..<secondEnd])
          if !nextChunk.isEmpty {
            playerState.player.appendContextQueue(playables: nextChunk)
            playerState.scheduleQueueSync()
          }
          var cursor = secondEnd
          if cursor < playables.count {
            playerState.setDeferredQueueFiller {
              guard cursor < playables.count else { return [] }
              let end = min(cursor + 24, playables.count)
              let slice = Array(playables[cursor..<end])
              cursor = end
              return slice
            }
          }
        }
      } else {
        playerState.play(context: PlayContext(containable: container, playables: playables))
      }
    }
    vibrate(.light)
  }

  static func randomLibrarySongs(excluding excludedSong: Song?, count: Int = 24) -> [Song] {
    guard let account = excludedSong?.account
      ?? AmperKit.shared.storage.settings.accounts.active.map({
        AmperKit.shared.storage.main.library.getAccount(info: $0)
      })
    else { return [] }
    return SongsLibraryPreloader.shared.sampleRandomSongs(
      account: account,
      excluding: excludedSong,
      count: count
    )
  }

  static func appendNonstopContinuation(
    for seedSong: Song,
    mode: NonstopPlaybackMode,
    playerState: PlayerState
  ) async {
    let isOffline = AmperKit.shared.storage.settings.user.isOfflineMode
    var songsToAppend: [Song] = []

    if mode == .smartAffinity {
      songsToAppend = ListeningIntelligenceStore.shared.selectSmartContinuation(
        after: seedSong,
        count: 24
      )
    } else if mode == .relatedSongs, !isOffline, let account = seedSong.account {
      if let similar = try? await AmperKit.shared.getMeta(account.info).librarySyncer
        .requestSimilarSongs(song: seedSong, count: 25) {
        songsToAppend = similar.filter { $0 != seedSong && $0.isAvailableToUser() }
      }
    }

    if songsToAppend.isEmpty {
      songsToAppend = randomLibrarySongs(excluding: seedSong, count: 24)
    }

    guard !songsToAppend.isEmpty else { return }
    guard playerState.currentlyPlaying?.asSong == seedSong else { return }
    playerState.player.appendContextQueue(playables: songsToAppend)
    playerState.scheduleQueueSync()
  }

  static func playShuffled(
    container: PlayableContainable,
    customContext: PlayContext? = nil,
    playerState: PlayerState
  ) {
    playerState.setDeferredQueueFiller(nil)
    if let customContext {
      playerState.playShuffled(context: customContext)
      vibrate(.light)
      return
    }
    let sourcePlayables = filteredPlayables(for: container)
    let contextName = container.name
    guard !sourcePlayables.isEmpty else { return }

    let initialBatchSize = 4
    let windowSize = 32
    if sourcePlayables.count > initialBatchSize {
      let shuffled = sourcePlayables.shuffled()
      let firstBatch = Array(shuffled.prefix(initialBatchSize))
      playerState.playShuffled(context: PlayContext(name: contextName, playables: firstBatch))
      let activeSeed = playerState.currentlyPlaying
      Task { @MainActor in
        try? await Task.sleep(for: .milliseconds(350))
        guard playerState.currentlyPlaying == activeSeed else { return }
        let secondEnd = min(windowSize, shuffled.count)
        let nextChunk = Array(shuffled[initialBatchSize..<secondEnd])
        if !nextChunk.isEmpty {
          playerState.player.appendContextQueue(playables: nextChunk)
          playerState.scheduleQueueSync()
        }
        var cursor = secondEnd
        if cursor < shuffled.count {
          playerState.setDeferredQueueFiller {
            guard cursor < shuffled.count else { return [] }
            let end = min(cursor + 24, shuffled.count)
            let slice = Array(shuffled[cursor..<end])
            cursor = end
            return slice
          }
        }
      }
    } else {
      let shuffled = sourcePlayables.shuffled()
      playerState.playShuffled(context: PlayContext(name: contextName, playables: shuffled))
    }
    vibrate(.light)
  }

  static func instantMix(song: Song, playerState: PlayerState) async {
    guard let account = song.account,
          AmperKit.shared.storage.settings.user.isOnlineMode
    else { return }
    do {
      let similar = try await AmperKit.shared.getMeta(account.info).librarySyncer
        .requestSimilarSongs(song: song, count: 99)
      var mixSongs = [song]
      mixSongs.append(contentsOf: similar.filter { $0 != song })
      if similar.isEmpty {
        NoticeCenter.shared.show(
          title: "No similar songs found",
          subtitle: song.title,
          style: .info
        )
      }
      playerState.play(context: PlayContext(name: "Instant Mix · \(song.title)", playables: mixSongs))
      vibrate(.light)
    } catch {
      AmperKit.shared.eventLogger.report(topic: "Instant Mix", error: error, displayPopup: false)
      NoticeCenter.shared.show(title: "Couldn't create Instant Mix", style: .error)
    }
  }

  static func insertUserQueue(container: PlayableContainable, playerState: PlayerState) {
    let playables = filteredPlayables(for: container)
    guard !playables.isEmpty else { return }
    playerState.player.insertUserQueue(playables: playables)
    playerState.syncQueues()
    vibrate(.light)
    NoticeCenter.shared.show(
      title: "Playing Next",
      subtitle: container.name,
      systemImage: "text.insert",
      style: .success
    )
  }

  static func appendUserQueue(container: PlayableContainable, playerState: PlayerState) {
    let playables = filteredPlayables(for: container)
    guard !playables.isEmpty else { return }
    playerState.player.appendUserQueue(playables: playables)
    playerState.syncQueues()
    vibrate(.light)
    NoticeCenter.shared.show(
      title: "Added to Queue",
      subtitle: container.name,
      systemImage: "text.append",
      style: .success
    )
  }

  static func insertContextQueue(container: PlayableContainable, playerState: PlayerState) {
    let playables = filteredPlayables(for: container)
    guard !playables.isEmpty else { return }
    playerState.player.insertContextQueue(playables: playables)
    playerState.syncQueues()
    vibrate(.light)
    NoticeCenter.shared.show(
      title: "Inserted in Context Queue",
      subtitle: container.name,
      systemImage: "text.insert",
      style: .success
    )
  }

  static func appendContextQueue(container: PlayableContainable, playerState: PlayerState) {
    let playables = filteredPlayables(for: container)
    guard !playables.isEmpty else { return }
    playerState.player.appendContextQueue(playables: playables)
    playerState.syncQueues()
    vibrate(.light)
    NoticeCenter.shared.show(
      title: "Appended to Context Queue",
      subtitle: container.name,
      systemImage: "text.append",
      style: .success
    )
  }

  static func insertPodcastQueue(container: PlayableContainable, playerState: PlayerState) {
    let playables = filteredPlayables(for: container)
    guard !playables.isEmpty else { return }
    playerState.player.insertPodcastQueue(playables: playables)
    playerState.syncQueues()
    vibrate(.light)
    NoticeCenter.shared.show(
      title: "Playing Podcast Next",
      subtitle: container.name,
      systemImage: "text.insert",
      style: .success
    )
  }

  static func appendPodcastQueue(container: PlayableContainable, playerState: PlayerState) {
    let playables = filteredPlayables(for: container)
    guard !playables.isEmpty else { return }
    playerState.player.appendPodcastQueue(playables: playables)
    playerState.syncQueues()
    vibrate(.light)
    NoticeCenter.shared.show(
      title: "Added to Podcast Queue",
      subtitle: container.name,
      systemImage: "text.append",
      style: .success
    )
  }

  static func toggleFavorite(container: PlayableContainable) async {
    guard container.isFavoritable,
          let account = container.account,
          AmperKit.shared.storage.settings.user.isOnlineMode
    else { return }
    do {
      try await container.remoteToggleFavorite(
        syncer: AmperKit.shared.getMeta(account.info).librarySyncer
      )
      AppThemeState.shared?.notifyEntityMutation()
      vibrate(.light)
    } catch {
      AmperKit.shared.eventLogger.report(topic: "Toggle Favorite", error: error, displayPopup: false)
      NoticeCenter.shared.show(title: "Couldn't update favorite", style: .error)
    }
  }

  static func setRating(container: PlayableContainable, rating: Int) async {
    guard container.isRateable,
          let account = container.account,
          AmperKit.shared.storage.settings.user.isOnlineMode
    else { return }
    let syncer = AmperKit.shared.getMeta(account.info).librarySyncer
    do {
      if let song = (container as? AbstractPlayable)?.asSong {
        try await syncer.setRating(song: song, rating: rating)
      } else if let album = container as? Album {
        try await syncer.setRating(album: album, rating: rating)
      } else if let artist = container as? Artist {
        try await syncer.setRating(artist: artist, rating: rating)
      }
      AppThemeState.shared?.notifyEntityMutation()
      vibrate(.light)
    } catch {
      AmperKit.shared.eventLogger.report(topic: "Set Rating", error: error, displayPopup: false)
      NoticeCenter.shared.show(title: "Couldn't update rating", style: .error)
    }
  }

  static func requestDownload(container: PlayableContainable, coordinator: AppCoordinator?) {
    guard AmperKit.shared.storage.settings.user.isOnlineMode else { return }
    let uncachedCount = container.playables.filter { !$0.isCached }.count
    guard uncachedCount > 0 else { return }
    if uncachedCount > AppDelegate.maxPlayablesDownloadsToAddAtOnceWithoutWarning,
       let coordinator {
      coordinator.pendingLargeDownload = container
      return
    }
    download(container: container, confirmedLargeDownload: true)
  }

  static func download(container: PlayableContainable, confirmedLargeDownload: Bool = false) {
    guard let account = container.account,
          AmperKit.shared.storage.settings.user.isOnlineMode
    else { return }
    let playables = container.playables.filter { !$0.isCached }
    guard !playables.isEmpty else { return }
    AmperKit.shared.getMeta(account.info).playableDownloadManager.download(objects: playables)
    vibrate(.light)
    NoticeCenter.shared.show(
      title: playables.count == 1 ? "Downloading Song" : "Downloading \(playables.count) Items",
      subtitle: container.name,
      systemImage: "arrow.down.circle.fill",
      style: .info
    )
  }

  static func removeCache(container: PlayableContainable) {
    if let account = container.account {
      AmperKit.shared.getMeta(account.info).playableDownloadManager
        .removeFinishedDownload(for: container.playables)
    }
    AmperKit.shared.storage.main.library.deleteCache(of: container)
    AmperKit.shared.storage.main.library.saveContext()
    AppThemeState.shared?.notifyEntityMutation()
    vibrate(.light)
    NoticeCenter.shared.show(
      title: "Removed Download",
      subtitle: container.name,
      systemImage: "trash",
      style: .info
    )
  }

  static func share(playable: AbstractPlayable) {
    guard let presenter = AppDelegate.topViewController(),
          let sourceView = presenter.view
    else { return }
    ShareSongAction.share(
      playable: playable,
      from: sourceView,
      presenter: presenter
    ) {
      guard let account = playable.account else { return nil }
      return AmperKit.shared.getMeta(account.info).playableDownloadManager
    }
  }

  static func deletePodcastEpisodeOnServer(_ episode: PodcastEpisode) async {
    guard let account = episode.account,
          AmperKit.shared.storage.settings.user.isOnlineMode
    else { return }
    do {
      try await AmperKit.shared.getMeta(account.info).librarySyncer
        .requestPodcastEpisodeDelete(podcastEpisode: episode)
      AppThemeState.shared?.notifyEntityMutation()
      NoticeCenter.shared.show(title: "Episode Deleted on Server", style: .info)
    } catch {
      AmperKit.shared.eventLogger.report(
        topic: "Podcast Episode Delete",
        error: error,
        displayPopup: false
      )
      NoticeCenter.shared.show(title: "Couldn't delete episode", style: .error)
    }
  }

  static func copyID(_ container: PlayableContainable) {
    UIPasteboard.general.string = container.id
    NoticeCenter.shared.show(
      title: "Copied ID",
      subtitle: container.id,
      systemImage: "doc.on.doc",
      style: .info
    )
  }

  private static func vibrate(_ type: Haptics) {
    type.vibrate(isHapticsEnabled: AmperKit.shared.storage.settings.user.isHapticsEnabled)
  }
}
