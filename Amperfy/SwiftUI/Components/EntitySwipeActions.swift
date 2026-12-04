//
//  EntitySwipeActions.swift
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

struct EntitySwipeActionsModifier: ViewModifier {
  let container: PlayableContainable
  var customPlayContext: PlayContext?

  @Environment(AppCoordinator.self)
  private var coordinator
  @Environment(PlayerState.self)
  private var playerState
  @Environment(AppThemeState.self)
  private var themeState

  private var swipeSettings: SwipeActionSettings {
    AmperKit.shared.storage.settings.user.swipeActionSettings
  }

  private func isActionAvailable(_ action: SwipeActionType) -> Bool {
    let isOnline = !themeState.isOfflineMode
    let hasCached = container.playables.hasCachedItems
    let isRadio = (container as? AbstractPlayable)?.isRadio ?? false

    switch action {
    case .insertUserQueue, .appendUserQueue, .insertContextQueue, .appendContextQueue:
      return container.playContextType == .music && (isOnline || hasCached)
    case .insertPodcastQueue, .appendPodcastQueue:
      return container.playContextType == .podcast && (isOnline || hasCached)
    case .download:
      return isOnline && container.isDownloadAvailable && !container.playables.isCachedCompletely
    case .removeFromCache:
      return hasCached
    case .addToPlaylist:
      return isOnline && container.playContextType == .music && !isRadio
    case .play:
      return isOnline || hasCached
    case .playShuffled:
      return (isOnline || hasCached) && container.playContextType == .music && !isRadio &&
        themeState.isPlayerShuffleButtonEnabled
    case .favorite:
      return isOnline && container.isFavoritable
    }
  }

  @ViewBuilder
  private func actionButton(for action: SwipeActionType) -> some View {
    Button {
      perform(action)
    } label: {
      Label(action.displayName, systemImage: symbolName(for: action))
    }
    .tint(tintColor(for: action))
  }

  private func perform(_ action: SwipeActionType) {
    switch action {
    case .insertUserQueue:
      EntityActionCoordinator.insertUserQueue(container: container, playerState: playerState)
    case .appendUserQueue:
      EntityActionCoordinator.appendUserQueue(container: container, playerState: playerState)
    case .insertContextQueue:
      EntityActionCoordinator.insertContextQueue(container: container, playerState: playerState)
    case .appendContextQueue:
      EntityActionCoordinator.appendContextQueue(container: container, playerState: playerState)
    case .insertPodcastQueue:
      EntityActionCoordinator.insertPodcastQueue(container: container, playerState: playerState)
    case .appendPodcastQueue:
      EntityActionCoordinator.appendPodcastQueue(container: container, playerState: playerState)
    case .download:
      EntityActionCoordinator.requestDownload(container: container, coordinator: coordinator)
    case .removeFromCache:
      EntityActionCoordinator.removeCache(container: container)
    case .addToPlaylist:
      let songs = container.playables.compactMap { $0.asSong }
      coordinator.openPlaylistPicker(for: songs)
    case .play:
      EntityActionCoordinator.play(
        container: container,
        customContext: customPlayContext,
        playerState: playerState
      )
    case .playShuffled:
      EntityActionCoordinator.playShuffled(
        container: container,
        customContext: customPlayContext,
        playerState: playerState
      )
    case .favorite:
      Task {
        await EntityActionCoordinator.toggleFavorite(container: container)
      }
    }
  }

  private func symbolName(for action: SwipeActionType) -> String {
    switch action {
    case .insertUserQueue, .insertContextQueue, .insertPodcastQueue: "text.insert"
    case .appendUserQueue, .appendContextQueue, .appendPodcastQueue: "text.append"
    case .download: "arrow.down.circle.fill"
    case .removeFromCache: "trash.fill"
    case .addToPlaylist: "text.badge.plus"
    case .play: "play.fill"
    case .playShuffled: "shuffle"
    case .favorite: container.isFavorite ? "heart.slash.fill" : "heart.fill"
    }
  }

  private func tintColor(for action: SwipeActionType) -> Color {
    switch action {
    case .insertUserQueue, .insertPodcastQueue, .play: .blue
    case .appendUserQueue, .appendPodcastQueue, .addToPlaylist: .indigo
    case .insertContextQueue, .appendContextQueue: .teal
    case .download: .green
    case .removeFromCache: .red
    case .playShuffled: .purple
    case .favorite: .pink
    }
  }

  func body(content: Content) -> some View {
    let _ = themeState.entityMutationRevision
    let defaultQueueAction: SwipeActionType = container.playContextType == .podcast
      ? .appendPodcastQueue
      : .appendUserQueue
    let leading: [SwipeActionType] = themeState.isShowAdvancedQueueActions
      ? swipeSettings.leading.filter { isActionAvailable($0) }
      : (isActionAvailable(defaultQueueAction) ? [defaultQueueAction] : [])
    let trailing: [SwipeActionType] = themeState.isShowAdvancedQueueActions
      ? swipeSettings.trailing.filter { isActionAvailable($0) }
      : (isActionAvailable(defaultQueueAction) ? [defaultQueueAction] : [])

    content
      .swipeActions(edge: .leading, allowsFullSwipe: !leading.isEmpty) {
        ForEach(leading, id: \.rawValue) { action in
          if themeState.isShowAdvancedQueueActions {
            actionButton(for: action)
          } else {
            Button {
              perform(action)
            } label: {
              Label("Add to Queue", systemImage: "text.append")
            }
            .tint(.indigo)
          }
        }
      }
      .swipeActions(edge: .trailing, allowsFullSwipe: !trailing.isEmpty) {
        ForEach(trailing, id: \.rawValue) { action in
          if themeState.isShowAdvancedQueueActions {
            actionButton(for: action)
          } else {
            Button {
              perform(action)
            } label: {
              Label("Add to Queue", systemImage: "text.append")
            }
            .tint(.indigo)
          }
        }
      }
  }
}

extension View {
  func entitySwipeActions(
    for container: PlayableContainable,
    playContext: PlayContext? = nil
  )
    -> some View {
    modifier(EntitySwipeActionsModifier(container: container, customPlayContext: playContext))
  }
}
