//
//  EntityArtworkView.swift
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
import UIKit

// MARK: - EntityArtworkView

struct EntityArtworkView: View {
  enum Source {
    case container(PlayableContainable)
    case entity(AbstractLibraryEntity)
    case placeholder(ArtworkType)
  }

  let source: Source
  var cornerRadius: CGFloat = 8
  var isCircular: Bool = false

  @Environment(AppThemeState.self)
  private var themeState

  init(
    container: PlayableContainable,
    cornerRadius: CGFloat = 8,
    isCircular: Bool = false
  ) {
    self.source = .container(container)
    self.cornerRadius = cornerRadius
    self.isCircular = isCircular
  }

  init(
    entity: AbstractLibraryEntity,
    cornerRadius: CGFloat = 8,
    isCircular: Bool = false
  ) {
    self.source = .entity(entity)
    self.cornerRadius = cornerRadius
    self.isCircular = isCircular
  }

  init(
    artworkType: ArtworkType,
    cornerRadius: CGFloat = 8,
    isCircular: Bool = false
  ) {
    self.source = .placeholder(artworkType)
    self.cornerRadius = cornerRadius
    self.isCircular = isCircular
  }

  var body: some View {
    artworkContent
      .aspectRatio(1, contentMode: .fit)
      .modifier(ArtworkClipModifier(cornerRadius: cornerRadius, isCircular: isCircular))
  }

  private var preferredTier: ArtworkCacheTier {
    cornerRadius >= 12 ? .detail : .thumbnail
  }

  @ViewBuilder
  private var artworkContent: some View {
    switch source {
    case let .container(container):
      let collection = container.getArtworkCollection(theme: themeState.themePreference)
      if let quad = collection.quadImageEntity, quad.count > 1,
         Set(quad.compactMap { $0.artwork?.id }).count > 1 {
        QuadArtworkGrid(entities: Array(quad.prefix(4)))
      } else if let single = collection.quadImageEntity?.first ?? collection.singleImageEntity {
        SingleEntityArtworkView(
          entity: single,
          fallbackType: collection.defaultArtworkType,
          triggerDownload: true,
          tier: preferredTier
        )
      } else {
        ArtworkPlaceholderView(artworkType: collection.defaultArtworkType)
      }

    case let .entity(entity):
      SingleEntityArtworkView(
        entity: entity,
        fallbackType: entity.getDefaultArtworkType(),
        triggerDownload: true,
        tier: preferredTier
      )

    case let .placeholder(type):
      ArtworkPlaceholderView(artworkType: type)
    }
  }
}

// MARK: - ArtworkClipModifier

private struct ArtworkClipModifier: ViewModifier {
  let cornerRadius: CGFloat
  let isCircular: Bool

  func body(content: Content) -> some View {
    if isCircular {
      content
        .clipShape(Circle())
        .overlay(
          Circle()
            .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5)
        )
    } else {
      let rect = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
      content
        .clipShape(rect)
        .overlay(
          rect
            .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5)
        )
    }
  }
}

// MARK: - QuadArtworkGrid

private struct QuadArtworkGrid: View {
  let entities: [AbstractLibraryEntity]

  var body: some View {
    GeometryReader { geo in
      let half = geo.size.width / 2
      VStack(spacing: 0) {
        HStack(spacing: 0) {
          cell(at: 0, size: half)
          cell(at: 1, size: half)
        }
        HStack(spacing: 0) {
          cell(at: 2, size: half)
          cell(at: 3, size: half)
        }
      }
    }
  }

  @ViewBuilder
  private func cell(at index: Int, size: CGFloat) -> some View {
    if index < entities.count {
      SingleEntityArtworkView(
        entity: entities[index],
        fallbackType: .song,
        triggerDownload: true
      )
      .frame(width: size, height: size)
      .clipped()
    } else {
      ArtworkPlaceholderView(artworkType: .song)
        .frame(width: size, height: size)
    }
  }
}

// MARK: - SingleEntityArtworkView

private struct SingleEntityArtworkView: View {
  let entity: AbstractLibraryEntity
  let fallbackType: ArtworkType
  let triggerDownload: Bool
  var tier: ArtworkCacheTier = .thumbnail

  @Environment(AppThemeState.self)
  private var themeState
  @State
  private var loadedImage: UIImage?
  @State
  private var downloadRevision = 0

  private var entityKey: String {
    entity.objectID.uriRepresentation().absoluteString
  }

  private var artworkDisplayPreference: ArtworkDisplayPreference {
    let accounts = AmperKit.shared.storage.settings.accounts
    if let accountInfo = entity.account?.info {
      return accounts.getSetting(accountInfo).read.artworkDisplayPreference
    }
    return accounts.activeSetting.read.artworkDisplayPreference
  }

  private var imagePath: String? {
    if let directPath = entity.imagePath(setting: artworkDisplayPreference) {
      return directPath
    }
    if let song = entity as? Song {
      return song.album?.imagePath(setting: artworkDisplayPreference)
    }
    return nil
  }

  private var fallbackArtworkToDownload: Artwork? {
    if let direct = entity.artwork {
      return direct
    }
    if let song = entity as? Song {
      return song.album?.artwork
    }
    return nil
  }

  private var immediateOrLoadedImage: UIImage? {
    if let path = imagePath, let cached = ArtworkImageCache.shared.cachedImage(for: path, tier: tier) {
      return cached
    }
    return loadedImage
  }

  var body: some View {
    ZStack {
      if let displayImage = immediateOrLoadedImage {
        Image(uiImage: displayImage)
          .resizable()
          .scaledToFill()
      } else {
        ArtworkPlaceholderView(artworkType: fallbackType)
      }
    }
    .task(id: "\(entityKey)|\(imagePath ?? "")|\(downloadRevision)") {
      await loadOrRequestArtwork()
    }
    .onReceive(
      NotificationCenter.default.publisher(for: .downloadFinishedSuccess)
    ) { notification in
      guard let downloadNotification = DownloadNotification.fromNotification(notification) else {
        return
      }
      let matchesArtwork = entity.artwork?.uniqueID == downloadNotification.id
        || (entity as? Song)?.album?.artwork?.uniqueID == downloadNotification.id
      let matchesPlayable = (entity as? AbstractPlayable)?.uniqueID == downloadNotification.id
      if matchesArtwork || matchesPlayable {
        if let path = imagePath {
          ArtworkImageCache.shared.invalidate(path: path)
        }
        downloadRevision &+= 1
      }
    }
  }

  @MainActor
  private func loadOrRequestArtwork() async {
    if let path = imagePath {
      if let cached = ArtworkImageCache.shared.cachedImage(for: path, tier: tier) {
        loadedImage = cached
        // If we got a thumbnail fallback for a detail tier, still upgrade to detail resolution
        if tier == .detail, let upgraded = await ArtworkImageCache.shared.loadImage(at: path, tier: .detail) {
          guard !Task.isCancelled else { return }
          loadedImage = upgraded
        }
        return
      }
      if let img = await ArtworkImageCache.shared.loadImage(at: path, tier: tier) {
        guard !Task.isCancelled else { return }
        loadedImage = img
        return
      }
      loadedImage = nil
    } else {
      loadedImage = nil
    }

    guard !Task.isCancelled else { return }
    if triggerDownload,
       let artwork = fallbackArtworkToDownload,
       let accountInfo = entity.account?.info,
       AmperKit.shared.storage.settings.user.isOnlineMode {
      AmperKit.shared.getMeta(accountInfo).artworkDownloadManager.download(object: artwork)
    }
  }
}

// MARK: - ArtworkPlaceholderView

struct ArtworkPlaceholderView: View {
  let artworkType: ArtworkType
  @Environment(AppThemeState.self)
  private var themeState

  var body: some View {
    ZStack {
      LinearGradient(
        colors: [
          themeState.accentColor.opacity(0.22),
          Color(.secondarySystemFill),
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
      )
      Image(systemName: symbolName)
        .font(.system(size: 24, weight: .medium))
        .foregroundStyle(.secondary)
    }
  }

  private var symbolName: String {
    switch artworkType {
    case .song: "music.note"
    case .album: "square.stack"
    case .artist: "music.mic"
    case .podcast, .podcastEpisode: "mic.fill"
    case .playlist: "music.note.list"
    case .genre: "guitars.fill"
    case .radio: "dot.radiowaves.left.and.right"
    case .folder: "folder.fill"
    }
  }
}
