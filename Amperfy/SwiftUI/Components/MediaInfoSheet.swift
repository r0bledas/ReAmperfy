//
//  MediaInfoSheet.swift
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

struct MediaInfoSheet: View {
  let container: PlayableContainable

  @Environment(\.dismiss)
  private var dismiss

  private var playable: AbstractPlayable? {
    container as? AbstractPlayable
  }

  private var song: Song? {
    playable?.asSong
  }

  private var album: Album? {
    container as? Album
  }

  private var artist: Artist? {
    container as? Artist
  }

  var body: some View {
    NavigationStack {
      List {
        Section {
          HStack(spacing: 14) {
            EntityArtworkView(
              container: container,
              cornerRadius: 10,
              isCircular: artist != nil
            )
            .frame(width: 72, height: 72)

            VStack(alignment: .leading, spacing: 4) {
              Text(container.name)
                .font(.headline)
                .lineLimit(2)
              if let subtitle = container.subtitle, !subtitle.isEmpty {
                Text(subtitle)
                  .font(.subheadline)
                  .foregroundStyle(.secondary)
                  .lineLimit(1)
              }
              if let subsubtitle = container.subsubtitle, !subsubtitle.isEmpty {
                Text(subsubtitle)
                  .font(.caption)
                  .foregroundStyle(.tertiary)
                  .lineLimit(1)
              }
            }
          }
          .padding(.vertical, 4)
        }

        if let playable {
          Section("Audio") {
            if let codec = playable.fileContentType ?? playable.contentType, !codec.isEmpty {
              infoRow("Format", codec)
            }
            if playable.bitrate > 0 {
              let kbps = playable.bitrate >= 1000 ? playable.bitrate / 1000 : playable.bitrate
              infoRow("Bitrate", "\(kbps) kbps")
            }
            if playable.replayGainTrackGain != 0 {
              infoRow("ReplayGain (Track)", String(format: "%+.2f dB", playable.replayGainTrackGain))
            }
            if playable.replayGainAlbumGain != 0 {
              infoRow("ReplayGain (Album)", String(format: "%+.2f dB", playable.replayGainAlbumGain))
            }
            if playable.size > 0 {
              infoRow("File Size", Int64(playable.size).asByteString)
            }
            if playable.duration > 0 {
              infoRow("Duration", playable.duration.asColonDurationString)
            }
            if playable.track > 0 {
              infoRow("Track", "\(playable.track)")
            }
            if let disc = playable.disk, !disc.isEmpty {
              infoRow("Disc", disc)
            }
            if playable.year > 0 {
              infoRow("Year", "\(playable.year)")
            }
            if let genreName = song?.genre?.name, !genreName.isEmpty {
              infoRow("Genre", genreName)
            }
            infoRow("Offline Cache", playable.isCached ? "Downloaded" : "Not Downloaded")
          }
        } else if let album {
          Section("Album Details") {
            if let artistName = album.artist?.name, !artistName.isEmpty {
              infoRow("Artist", artistName)
            }
            if let genreName = album.genre?.name, !genreName.isEmpty {
              infoRow("Genre", genreName)
            }
            if album.year > 0 {
              infoRow("Year", "\(album.year)")
            }
            infoRow("Songs", "\(album.songCount)")
            if album.duration > 0 {
              infoRow("Duration", album.duration.asDurationShortString)
            }
            infoRow("Offline Cache", album.isCached ? "Downloaded" : "Partial / Streaming")
          }
        } else if let artist {
          Section("Artist Details") {
            infoRow("Albums", "\(artist.albumCount)")
            infoRow("Songs", "\(artist.songCount)")
            if artist.duration > 0 {
              infoRow("Duration", artist.duration.asDurationShortString)
            }
          }
        }

        if let entity = container as? AbstractLibraryEntity {
          Section("Library") {
            infoRow("Play Count", "\(entity.playCount)")
            if let lastPlayed = entity.lastTimePlayed {
              infoRow("Last Played", lastPlayed.formatted(date: .abbreviated, time: .shortened))
            }
            if entity.rating > 0 {
              infoRow("Rating", String(repeating: "★", count: entity.rating))
            }
            infoRow("Favorite", entity.isFavorite ? "Yes" : "No")
          }
        }

        listeningIntelligenceSection

        Section("Identifier") {
          HStack {
            Text("Server ID")
            Spacer()
            Text(container.id.isEmpty ? "–" : container.id)
              .font(.caption.monospaced())
              .foregroundStyle(.secondary)
              .lineLimit(1)
          }
          if !container.id.isEmpty {
            Button {
              EntityActionCoordinator.copyID(container)
            } label: {
              Label("Copy ID", systemImage: "doc.on.doc")
            }
          }
        }
      }
      .navigationTitle("Info")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .confirmationAction) {
          Button("Done") { dismiss() }
        }
      }
    }
    .presentationDetents([.medium, .large])
  }

  private func infoRow(_ label: String, _ value: String) -> some View {
    HStack {
      Text(label)
      Spacer()
      Text(value)
        .foregroundStyle(.secondary)
        .multilineTextAlignment(.trailing)
    }
  }

  @ViewBuilder
  private var listeningIntelligenceSection: some View {
    let store = ListeningIntelligenceStore.shared
    if let song, let prof = store.songProfile(songID: song.id, accountIdent: song.account?.info.ident) {
      Section("Listening Activity") {
        infoRow("Listening Time", ListeningIntelligenceStore.formatListeningDuration(prof.totalListenedSeconds))
        infoRow("Avg Completion", "\(Int((prof.averageCompletion * 100).rounded()))%")
        infoRow("Played / Skipped", "\(prof.completedCount) finished · \(prof.earlySkipCount) skipped")
        if (prof.rewindCount + prof.replayCount) > 0 {
          infoRow("Replays", "\(prof.rewindCount + prof.replayCount)×")
        }
        if let incoming = store.bestIncomingSongTransition(for: song.id, accountIdent: song.account?.info.ident) {
          infoRow("Plays Well After", incoming.sourceName)
        }
        if let outgoing = store.bestOutgoingSongTransition(for: song.id, accountIdent: song.account?.info.ident) {
          infoRow("Plays Well Before", outgoing.targetName)
        }
      }
    } else if let album, let summary = store.albumSummary(albumID: album.id, accountIdent: album.account?.info.ident) {
      Section("Listening Activity") {
        infoRow("Listening Time", ListeningIntelligenceStore.formatListeningDuration(summary.totalListenedSeconds))
        infoRow("Avg Completion", "\(Int((summary.averageCompletion * 100).rounded()))%")
        if let topTitle = summary.topRetentionSongTitle {
          infoRow("Top Track", topTitle)
        }
      }
    } else if let artist,
              let prof = store.artistProfile(
                artistID: artist.id,
                artistName: artist.name,
                accountIdent: artist.account?.info.ident
              ) {
      Section("Listening Activity") {
        infoRow("Listening Time", ListeningIntelligenceStore.formatListeningDuration(prof.totalListenedSeconds))
        infoRow("Avg Completion", "\(Int((prof.averageCompletion * 100).rounded()))%")
        if let outgoing = store.bestOutgoingArtistTransition(
          for: prof.entityID,
          accountIdent: artist.account?.info.ident
        ) {
          infoRow("Similar Flow", outgoing.targetName)
        }
      }
    }
  }
}
