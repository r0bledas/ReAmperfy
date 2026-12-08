//
//  NavigationDestinations.swift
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
import SwiftUI

extension View {
  func amperfyDestinations(account: Account) -> some View {
    navigationDestination(for: AppCoordinator.AppRoute.self) { route in
      RouteDestinationView(account: account, route: route)
    }
  }

  /// Keeps the search bar permanently visible on iOS instead of flashing during push
  /// transitions and collapsing behind the navigation bar.
  @ViewBuilder
  func alwaysVisibleSearchable(text: Binding<String>, prompt: String = "Search...") -> some View {
    #if targetEnvironment(macCatalyst)
      self
        .searchable(text: text, placement: .automatic, prompt: prompt)
        .scrollDismissesKeyboard(.immediately)
    #else
      self
        .searchable(text: text, placement: .navigationBarDrawer(displayMode: .always), prompt: prompt)
        .scrollDismissesKeyboard(.immediately)
    #endif
  }
}

// MARK: - RouteDestinationView

private struct RouteDestinationView: View {
  let account: Account
  let route: AppCoordinator.AppRoute

  private var context: NSManagedObjectContext {
    appDelegate.storage.main.context
  }

  var body: some View {
    switch route {
    case let .libraryCategory(category):
      switch category {
      case .artists:
        ArtistsView(account: account, initialFilter: .albumArtists)
      case .favoriteArtists:
        ArtistsView(account: account, initialFilter: .favorites)
      case .albums:
        AlbumsView(account: account, category: .all)
      case .favoriteAlbums:
        AlbumsView(account: account, category: .favorites)
      case .newestAlbums:
        AlbumsView(account: account, category: .newest)
      case .recentAlbums:
        AlbumsView(account: account, category: .recent)
      case .songs:
        SongsView(account: account, category: .all)
      case .favoriteSongs:
        SongsView(account: account, category: .favorites)
      case .genres:
        GenresView(account: account)
      case .directories:
        MusicFoldersView(account: account)
      case .playlists:
        PlaylistsView(account: account)
      case .podcasts:
        PodcastsView(account: account)
      case .downloads:
        DownloadsView(account: account)
      case .radios:
        RadiosView(account: account)
      }

    case let .album(objectID, scrollToSongID):
      if let albumMO = try? context.existingObject(with: objectID) as? AlbumMO {
        AlbumDetailView(
          account: account,
          album: Album(managedObject: albumMO),
          scrollToSongID: scrollToSongID
        )
      } else {
        missingContentView("Album")
      }

    case let .artist(objectID):
      if let artistMO = try? context.existingObject(with: objectID) as? ArtistMO {
        ArtistDetailView(account: account, artist: Artist(managedObject: artistMO))
      } else {
        missingContentView("Artist")
      }

    case let .genre(objectID):
      if let genreMO = try? context.existingObject(with: objectID) as? GenreMO {
        GenreDetailView(account: account, genre: Genre(managedObject: genreMO))
      } else {
        missingContentView("Genre")
      }

    case let .playlist(objectID):
      if let playlistMO = try? context.existingObject(with: objectID) as? PlaylistMO {
        PlaylistDetailView(
          account: account,
          playlist: Playlist(library: appDelegate.storage.main.library, managedObject: playlistMO)
        )
      } else {
        missingContentView("Playlist")
      }

    case let .podcast(objectID, scrollToEpisodeID):
      if let podcastMO = try? context.existingObject(with: objectID) as? PodcastMO {
        PodcastDetailView(
          account: account,
          podcast: Podcast(managedObject: podcastMO),
          scrollToEpisodeID: scrollToEpisodeID
        )
      } else {
        missingContentView("Podcast")
      }

    case let .musicFolder(objectID):
      if let folderMO = try? context.existingObject(with: objectID) as? MusicFolderMO {
        IndexesView(account: account, musicFolder: MusicFolder(managedObject: folderMO))
      } else {
        missingContentView("Music Folder")
      }

    case let .directory(objectID):
      if let dirMO = try? context.existingObject(with: objectID) as? DirectoryMO {
        DirectoryDetailView(account: account, directory: Directory(managedObject: dirMO))
      } else {
        missingContentView("Directory")
      }
    }
  }

  private func missingContentView(_ name: String) -> some View {
    ContentUnavailableView(
      "\(name) Not Found",
      systemImage: "exclamationmark.triangle",
      description: Text("This item is no longer in your library.")
    )
  }
}
