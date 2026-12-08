//
//  MediaRowViews.swift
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

// MARK: - SongRowView

struct SongRowView: View {
  let song: Song
  var showTrackNumber: Bool = false
  var showArtwork: Bool = true
  var allowsSwipeActions: Bool = true
  var customPlayContext: PlayContext?
  var onTap: (() -> ())?

  @Environment(PlayerState.self)
  private var playerState
  @Environment(AppThemeState.self)
  private var themeState

  private var isCurrentlyPlaying: Bool {
    playerState.currentlyPlaying?.asSong == song
  }

  private var isAvailable: Bool {
    song.isAvailableToUser() && (!themeState.isOfflineMode || song.isCached)
  }

  var body: some View {
    let _ = themeState.entityMutationRevision
    rowContent
      .entityContextMenu(for: song, playContext: customPlayContext)
      .modifier(ConditionalSwipeActionsModifier(
        isEnabled: allowsSwipeActions,
        container: song,
        customPlayContext: customPlayContext
      ))
  }

  private var shouldShowArtwork: Bool {
    showArtwork || themeState.isAlwaysShowSongArtwork
  }

  private var rowContent: some View {
    HStack(spacing: 12) {
      if shouldShowArtwork {
        ZStack {
          EntityArtworkView(entity: song, cornerRadius: 6)
            .frame(width: 48, height: 48)
          if isCurrentlyPlaying {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
              .fill(.black.opacity(0.45))
              .frame(width: 48, height: 48)
            NowPlayingIndicatorView(isPlaying: playerState.isPlaying, color: .white)
          }
        }
      } else if showTrackNumber {
        ZStack {
          if isCurrentlyPlaying {
            NowPlayingIndicatorView(isPlaying: playerState.isPlaying, color: themeState.accentColor)
          } else {
            let displayTrack = song.trackInDisc
            Text(displayTrack > 0 ? "\(displayTrack)" : "–")
              .font(.subheadline.monospacedDigit())
              .foregroundStyle(.secondary)
          }
        }
        .frame(width: 28, alignment: .center)
      }

      VStack(alignment: .leading, spacing: 2) {
        Text(song.title)
          .font(.body)
          .fontWeight(isCurrentlyPlaying ? .semibold : .regular)
          .foregroundStyle(isCurrentlyPlaying ? themeState.accentColor : (isAvailable ? .primary : .secondary))
          .lineLimit(1)

        HStack(spacing: 4) {
          if song.isCached {
            Image(systemName: "arrow.down.circle.fill")
              .font(.caption2)
              .foregroundStyle(.secondary)
          }
          Text(song.creatorName)
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .lineLimit(1)
          if themeState.isShowRating, song.rating > 0 {
            Text("· " + String(repeating: "★", count: song.rating))
              .font(.caption2)
              .foregroundStyle(.orange)
              .lineLimit(1)
          }
        }
      }

      Spacer(minLength: 8)

      if themeState.isShowSongDuration, song.duration > 0 {
        Text(song.duration.asColonDurationString)
          .font(.caption.monospacedDigit())
          .foregroundStyle(.secondary)
      }

      if themeState.isShowRowFavoriteButton, !themeState.isOfflineMode, song.isFavoritable {
        Button {
          Task { await EntityActionCoordinator.toggleFavorite(container: song) }
        } label: {
          Image(systemName: song.isFavorite ? "heart.fill" : "heart")
            .font(.subheadline)
            .foregroundStyle(song.isFavorite ? Color.primary : Color.secondary)
            .frame(width: 30, height: 30)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(song.isFavorite ? "Unfavorite" : "Favorite")
      } else if song.isFavorite {
        Image(systemName: "heart.fill")
          .font(.caption)
          .foregroundStyle(Color.primary)
      }

      Menu {
        EntityMenuContent(container: song, customPlayContext: customPlayContext)
      } label: {
        Image(systemName: "ellipsis")
          .font(.subheadline)
          .foregroundStyle(.secondary)
          .frame(width: 28, height: 28)
          .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
    }
    .contentShape(Rectangle())
    .opacity(isAvailable ? 1.0 : 0.55)
    .onTapGesture {
      guard isAvailable else { return }
      if let onTap {
        onTap()
      } else {
        EntityActionCoordinator.play(
          container: song,
          customContext: customPlayContext,
          playerState: playerState
        )
      }
    }
  }
}

private struct ConditionalSwipeActionsModifier: ViewModifier {
  let isEnabled: Bool
  let container: PlayableContainable
  var customPlayContext: PlayContext?

  func body(content: Content) -> some View {
    if isEnabled {
      content.entitySwipeActions(for: container, playContext: customPlayContext)
    } else {
      content
    }
  }
}

// MARK: - AlbumRowView

struct AlbumRowView: View {
  let album: Album
  @Environment(AppThemeState.self)
  private var themeState

  var body: some View {
    let _ = themeState.entityMutationRevision
    HStack(spacing: 12) {
      EntityArtworkView(container: album, cornerRadius: 8)
        .frame(width: 52, height: 52)

      VStack(alignment: .leading, spacing: 2) {
        Text(album.name)
          .font(.body)
          .foregroundStyle(.primary)
          .lineLimit(1)
        HStack(spacing: 4) {
          if album.isCached {
            Image(systemName: "arrow.down.circle.fill")
              .font(.caption2)
              .foregroundStyle(.secondary)
          }
          Text(subtitleText)
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .lineLimit(1)
        }
      }

      Spacer(minLength: 8)

      if themeState.isShowRowFavoriteButton, !themeState.isOfflineMode, album.isFavoritable {
        Button {
          Task { await EntityActionCoordinator.toggleFavorite(container: album) }
        } label: {
          Image(systemName: album.isFavorite ? "heart.fill" : "heart")
            .font(.subheadline)
            .foregroundStyle(album.isFavorite ? Color.primary : Color.secondary)
            .frame(width: 30, height: 30)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(album.isFavorite ? "Unfavorite Album" : "Favorite Album")
      } else if album.isFavorite {
        Image(systemName: "heart.fill")
          .font(.caption)
          .foregroundStyle(Color.primary)
      }

      Menu {
        EntityMenuContent(container: album)
      } label: {
        Image(systemName: "ellipsis")
          .font(.subheadline)
          .foregroundStyle(.secondary)
          .frame(width: 28, height: 28)
          .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
    }
    .contentShape(Rectangle())
    .entityContextMenu(for: album)
    .entitySwipeActions(for: album)
  }

  private var subtitleText: String {
    var parts: [String] = []
    if let artistName = album.artist?.name, !artistName.isEmpty {
      parts.append(artistName)
    }
    if album.year > 0 {
      parts.append("\(album.year)")
    }
    if themeState.isShowAlbumDuration, album.duration > 0 {
      parts.append(album.duration.asDurationShortString)
    }
    return parts.joined(separator: " · ")
  }
}

// MARK: - ArtistRowView

struct ArtistRowView: View {
  let artist: Artist
  @Environment(AppThemeState.self)
  private var themeState

  var body: some View {
    let _ = themeState.entityMutationRevision
    HStack(spacing: 12) {
      EntityArtworkView(container: artist, isCircular: true)
        .frame(width: 48, height: 48)

      VStack(alignment: .leading, spacing: 2) {
        Text(artist.name)
          .font(.body)
          .foregroundStyle(.primary)
          .lineLimit(1)
        Text(subtitleText)
          .font(.subheadline)
          .foregroundStyle(.secondary)
          .lineLimit(1)
      }

      Spacer(minLength: 8)

      if artist.isFavorite {
        Image(systemName: "heart.fill")
          .font(.caption)
          .foregroundStyle(Color.primary)
      }
    }
    .contentShape(Rectangle())
    .entityContextMenu(for: artist)
    .entitySwipeActions(for: artist)
  }

  private var subtitleText: String {
    var parts: [String] = []
    if artist.albumCount > 0 {
      parts.append("\(artist.albumCount) \(artist.albumCount == 1 ? "Album" : "Albums")")
    }
    if themeState.isShowArtistDuration, artist.duration > 0 {
      parts.append(artist.duration.asDurationShortString)
    }
    return parts.isEmpty ? "Artist" : parts.joined(separator: " · ")
  }
}

// MARK: - PlaylistRowView

struct PlaylistRowView: View {
  let playlist: Playlist
  var allowsSwipeActions: Bool = true
  @Environment(AppThemeState.self)
  private var themeState

  var body: some View {
    let _ = themeState.entityMutationRevision
    HStack(spacing: 12) {
      EntityArtworkView(container: playlist, cornerRadius: 8)
        .frame(width: 52, height: 52)

      VStack(alignment: .leading, spacing: 2) {
        Text(playlist.name)
          .font(.body)
          .foregroundStyle(.primary)
          .lineLimit(1)
        HStack(spacing: 4) {
          if playlist.isCached {
            Image(systemName: "arrow.down.circle.fill")
              .font(.caption2)
              .foregroundStyle(.secondary)
          }
          Text(playlist.info(for: nil, details: DetailInfoType(type: .short, settings: AmperKit.shared.storage.settings)))
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .lineLimit(1)
        }
      }

      Spacer(minLength: 8)

      Menu {
        EntityMenuContent(container: playlist)
      } label: {
        Image(systemName: "ellipsis")
          .font(.subheadline)
          .foregroundStyle(.secondary)
          .frame(width: 28, height: 28)
          .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
    }
    .contentShape(Rectangle())
    .entityContextMenu(for: playlist)
    .modifier(ConditionalSwipeActionsModifier(
      isEnabled: allowsSwipeActions,
      container: playlist
    ))
  }
}

// MARK: - PodcastRowView

struct PodcastRowView: View {
  let podcast: Podcast

  var body: some View {
    HStack(spacing: 12) {
      EntityArtworkView(container: podcast, cornerRadius: 8)
        .frame(width: 56, height: 56)

      VStack(alignment: .leading, spacing: 2) {
        Text(podcast.title)
          .font(.body)
          .foregroundStyle(.primary)
          .lineLimit(1)
        Text("\(podcast.episodeCount) \(podcast.episodeCount == 1 ? "Episode" : "Episodes")")
          .font(.subheadline)
          .foregroundStyle(.secondary)
          .lineLimit(1)
      }

      Spacer(minLength: 8)
    }
    .contentShape(Rectangle())
    .entityContextMenu(for: podcast)
    .entitySwipeActions(for: podcast)
  }
}

// MARK: - PodcastEpisodeRowView

struct PodcastEpisodeRowView: View {
  let episode: PodcastEpisode
  var onTap: (() -> ())?

  @Environment(PlayerState.self)
  private var playerState
  @Environment(AppThemeState.self)
  private var themeState

  private var isCurrentlyPlaying: Bool {
    playerState.currentlyPlaying?.asPodcastEpisode == episode
  }

  private var isAvailable: Bool {
    episode.isAvailableToUser() && (!themeState.isOfflineMode || episode.isCached)
  }

  var body: some View {
    let _ = themeState.entityMutationRevision
    HStack(spacing: 12) {
      EntityArtworkView(entity: episode, cornerRadius: 8)
        .frame(width: 52, height: 52)

      VStack(alignment: .leading, spacing: 3) {
        Text(episode.title)
          .font(.body)
          .fontWeight(isCurrentlyPlaying ? .semibold : .regular)
          .foregroundStyle(isCurrentlyPlaying ? themeState.accentColor : (isAvailable ? .primary : .secondary))
          .lineLimit(2)

        HStack(spacing: 6) {
          if episode.isCached {
            Image(systemName: "arrow.down.circle.fill")
              .font(.caption2)
              .foregroundStyle(.secondary)
          }
          Text(episode.publishDate.formatted(date: .abbreviated, time: .omitted))
            .font(.caption)
            .foregroundStyle(.secondary)
          if episode.duration > 0 {
            Text("· \(episode.duration.asDurationShortString)")
              .font(.caption)
              .foregroundStyle(.secondary)
          }
        }

        if let progress = episode.playProgressPercent, progress > 0, progress < 0.98 {
          ProgressView(value: Double(progress))
            .progressViewStyle(.linear)
            .tint(themeState.accentColor)
            .frame(maxWidth: 140)
        }
      }

      Spacer(minLength: 8)

      Menu {
        EntityMenuContent(container: episode)
      } label: {
        Image(systemName: "ellipsis")
          .font(.subheadline)
          .foregroundStyle(.secondary)
          .frame(width: 28, height: 28)
          .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
    }
    .contentShape(Rectangle())
    .opacity(isAvailable ? 1.0 : 0.55)
    .onTapGesture {
      guard isAvailable else { return }
      if let onTap {
        onTap()
      } else {
        EntityActionCoordinator.play(container: episode, playerState: playerState)
      }
    }
    .entityContextMenu(for: episode)
    .entitySwipeActions(for: episode)
  }
}

// MARK: - RadioRowView

struct RadioRowView: View {
  let radio: Radio
  @Environment(PlayerState.self)
  private var playerState
  @Environment(AppThemeState.self)
  private var themeState

  private var isCurrentlyPlaying: Bool {
    playerState.currentlyPlaying?.asRadio == radio
  }

  private var isAvailable: Bool {
    !themeState.isOfflineMode
  }

  var body: some View {
    HStack(spacing: 12) {
      EntityArtworkView(entity: radio, cornerRadius: 8)
        .frame(width: 48, height: 48)

      VStack(alignment: .leading, spacing: 2) {
        Text(radio.title)
          .font(.body)
          .fontWeight(isCurrentlyPlaying ? .semibold : .regular)
          .foregroundStyle(isCurrentlyPlaying ? themeState.accentColor : (isAvailable ? .primary : .secondary))
          .lineLimit(1)
        Text("Internet Radio")
          .font(.subheadline)
          .foregroundStyle(.secondary)
      }

      Spacer(minLength: 8)

      if isCurrentlyPlaying {
        NowPlayingIndicatorView(isPlaying: playerState.isPlaying, color: themeState.accentColor)
      }
    }
    .contentShape(Rectangle())
    .opacity(isAvailable ? 1.0 : 0.55)
    .onTapGesture {
      guard isAvailable else { return }
      EntityActionCoordinator.play(container: radio, playerState: playerState)
    }
    .entityContextMenu(for: radio)
    .entitySwipeActions(for: radio)
  }
}

// MARK: - GenreRowView

struct GenreRowView: View {
  let genre: Genre

  var body: some View {
    HStack(spacing: 12) {
      EntityArtworkView(container: genre, cornerRadius: 8)
        .frame(width: 48, height: 48)

      VStack(alignment: .leading, spacing: 2) {
        Text(genre.name)
          .font(.body)
          .foregroundStyle(.primary)
          .lineLimit(1)
        Text("\(genre.albumCount) Albums · \(genre.songCount) Songs")
          .font(.subheadline)
          .foregroundStyle(.secondary)
          .lineLimit(1)
      }

      Spacer(minLength: 8)
    }
    .contentShape(Rectangle())
    .entityContextMenu(for: genre)
    .entitySwipeActions(for: genre)
  }
}

// MARK: - DirectoryRowView

struct DirectoryRowView: View {
  let directory: Directory

  var body: some View {
    HStack(spacing: 12) {
      Image(systemName: "folder.fill")
        .font(.title2)
        .foregroundStyle(Color.accentColor)
        .frame(width: 40, height: 40)

      VStack(alignment: .leading, spacing: 2) {
        Text(directory.name)
          .font(.body)
          .foregroundStyle(.primary)
          .lineLimit(1)
        Text("\(directory.subdirectoryCount) Folders · \(directory.songCount) Songs")
          .font(.subheadline)
          .foregroundStyle(.secondary)
          .lineLimit(1)
      }

      Menu {
        EntityMenuContent(container: directory)
      } label: {
        Image(systemName: "ellipsis")
          .font(.subheadline)
          .foregroundStyle(.secondary)
          .frame(width: 28, height: 28)
          .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
    }
    .contentShape(Rectangle())
    .entityContextMenu(for: directory)
    .entitySwipeActions(for: directory)
  }
}

// MARK: - SkeletonBackboneRows

/// Lightweight placeholder rows displayed for the first frame while a detail screen's
/// local CoreData query runs asynchronously after the navigation push animation begins.
struct SkeletonBackboneRows: View {
  var count: Int = 5
  var showArtwork: Bool = true

  var body: some View {
    ForEach(0 ..< count, id: \.self) { idx in
      HStack(spacing: 12) {
        if showArtwork {
          RoundedRectangle(cornerRadius: 6, style: .continuous)
            .fill(Color(.tertiarySystemFill))
            .frame(width: 48, height: 48)
        } else {
          RoundedRectangle(cornerRadius: 4, style: .continuous)
            .fill(Color(.tertiarySystemFill))
            .frame(width: 22, height: 14)
        }

        VStack(alignment: .leading, spacing: 6) {
          RoundedRectangle(cornerRadius: 4, style: .continuous)
            .fill(Color(.tertiarySystemFill))
            .frame(width: idx.isMultiple(of: 2) ? 180 : 140, height: 14)
          RoundedRectangle(cornerRadius: 4, style: .continuous)
            .fill(Color(.quaternarySystemFill))
            .frame(width: idx.isMultiple(of: 2) ? 110 : 90, height: 11)
        }

        Spacer()
      }
      .padding(.vertical, 4)
      .redacted(reason: .placeholder)
      .listRowSeparator(.hidden)
    }
  }
}
