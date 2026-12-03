//
//  LyricsPlayerView.swift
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
import CoreMedia
import SwiftUI

struct LyricsPlayerView: View {
  let song: Song?
  var seekOnTap: Bool = true

  @Environment(PlayerState.self)
  private var playerState
  @Environment(AppThemeState.self)
  private var themeState

  @State
  private var lyrics: StructuredLyrics?
  @State
  private var isLoading = false

  private var isTrackingCurrentSong: Bool {
    guard let song else { return false }
    return playerState.currentlyPlaying?.asSong == song
  }

  private var activeLineIndex: Int? {
    guard isTrackingCurrentSong, let lyrics, lyrics.synced else { return nil }
    let currentMs = Int(playerState.currentLyricsTime.seconds * 1000) - lyrics.offset
    var matchedIndex: Int?
    for (idx, line) in lyrics.line.enumerated() {
      if let start = line.start, start <= currentMs {
        matchedIndex = idx
      } else {
        break
      }
    }
    return matchedIndex
  }

  var body: some View {
    Group {
      if isLoading {
        ProgressView("Loading Lyrics…")
          .frame(maxWidth: .infinity, maxHeight: .infinity)
      } else if let lyrics, !lyrics.line.isEmpty {
        ScrollViewReader { proxy in
          ScrollView(showsIndicators: false) {
            LazyVStack(alignment: .leading, spacing: 18) {
              ForEach(Array(lyrics.line.enumerated()), id: \.offset) { idx, line in
                let isActive = !lyrics.synced || !isTrackingCurrentSong || idx == activeLineIndex
                Text(line.value.isEmpty ? "♪" : line.value)
                  .font(.title3.weight(isActive ? .bold : .semibold))
                  .foregroundStyle(isActive ? Color.primary : Color.secondary.opacity(0.65))
                  .frame(maxWidth: .infinity, alignment: .leading)
                  .contentShape(Rectangle())
                  .id(idx)
                  .onTapGesture {
                    if seekOnTap, isTrackingCurrentSong, lyrics.synced, line.start != nil {
                      playerState.seek(to: line.startTime.seconds)
                    }
                  }
              }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 32)
          }
          .onChange(of: activeLineIndex) { _, newIdx in
            guard let newIdx else { return }
            if themeState.isLyricsSmoothScrolling {
              withAnimation(.easeInOut(duration: 0.35)) {
                proxy.scrollTo(newIdx, anchor: .center)
              }
            } else {
              proxy.scrollTo(newIdx, anchor: .center)
            }
          }
        }
      } else {
        ContentUnavailableView(
          "No Lyrics Available",
          systemImage: "quote.bubble",
          description: Text("Lyrics could not be found for this track.")
        )
      }
    }
    .onAppear {
      if isTrackingCurrentSong {
        playerState.isLyricsActive = true
      }
    }
    .onDisappear {
      if isTrackingCurrentSong {
        playerState.isLyricsActive = false
      }
    }
    .task(id: song?.managedObject.objectID) {
      await loadLyrics()
    }
  }

  @MainActor
  private func loadLyrics() async {
    guard let song, let account = song.account else {
      lyrics = nil
      return
    }
    isLoading = true
    defer { isLoading = false }

    let syncer = appDelegate.getMeta(account.info).librarySyncer
    if song.lyricsRelFilePath == nil, appDelegate.storage.settings.user.isOnlineMode {
      try? await syncer.sync(song: song)
    }

    guard let relPath = song.lyricsRelFilePath else {
      lyrics = nil
      return
    }

    do {
      let list = try await syncer.parseLyrics(relFilePath: relPath)
      lyrics = list.getFirstSyncedLyricsOrUnsyncedAsDefault()
    } catch {
      lyrics = nil
    }
  }
}

// MARK: - LyricsSheet

struct LyricsSheet: View {
  let song: Song
  @Environment(\.dismiss)
  private var dismiss

  var body: some View {
    NavigationStack {
      LyricsPlayerView(song: song, seekOnTap: false)
        .navigationTitle(song.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
          ToolbarItem(placement: .confirmationAction) {
            Button("Done") { dismiss() }
          }
        }
    }
  }
}
