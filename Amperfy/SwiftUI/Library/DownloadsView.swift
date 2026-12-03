//
//  DownloadsView.swift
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

struct DownloadsView: View {
  let account: Account

  @Environment(PlayerState.self)
  private var playerState
  @Environment(AppThemeState.self)
  private var themeState

  @State
  private var observer = FetchedResultsObserver<DownloadMO>()
  @State
  private var frc: DownloadsFetchedResultsController?
  @State
  private var cacheSizeText: String = ""

  private var downloads: [Download] {
    observer.objects.map { Download(managedObject: $0) }
  }

  private var activeCount: Int {
    downloads.filter { !$0.isFinishedSuccessfully && $0.error == nil }.count
  }

  private var completedCount: Int {
    downloads.filter { $0.isFinishedSuccessfully }.count
  }

  private var failedCount: Int {
    downloads.filter { $0.error != nil }.count
  }

  private var downloadManager: DownloadManageable {
    appDelegate.getMeta(account.info).playableDownloadManager
  }

  var body: some View {
    Group {
      if downloads.isEmpty {
        ContentUnavailableView {
          Label("No Downloads", systemImage: "arrow.down.circle")
        } description: {
          Text(
            cacheSizeText.isEmpty
              ? "Downloaded songs and podcast episodes appear here."
              : "Downloaded songs and podcast episodes appear here.\nCached media: \(cacheSizeText)"
          )
        }
      } else {
        List {
          Section {
            HStack(spacing: 16) {
              summaryBadge(title: "Active", value: "\(activeCount)", color: themeState.accentColor)
              summaryBadge(title: "Done", value: "\(completedCount)", color: .green)
              if failedCount > 0 {
                summaryBadge(title: "Failed", value: "\(failedCount)", color: .red)
              }
              Spacer()
              if !cacheSizeText.isEmpty {
                VStack(alignment: .trailing, spacing: 2) {
                  Text("Cache")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                  Text(cacheSizeText)
                    .font(.caption.weight(.semibold).monospacedDigit())
                }
              }
            }
            .padding(.vertical, 4)
          }

          Section {
            ForEach(downloads, id: \.managedObject.objectID) { download in
              HStack(spacing: 12) {
                if let playable = download.element as? AbstractPlayable {
                  EntityArtworkView(entity: playable, cornerRadius: 6)
                    .frame(width: 44, height: 44)
                } else {
                  Image(systemName: "arrow.down.circle")
                    .font(.title2)
                    .frame(width: 44, height: 44)
                }

                VStack(alignment: .leading, spacing: 3) {
                  Text(download.title)
                    .font(.body)
                    .lineLimit(1)

                  if let error = download.error {
                    Text("Failed: \(error.description)")
                      .font(.caption)
                      .foregroundStyle(.red)
                  } else if download.isFinishedSuccessfully {
                    Text("Downloaded" + (download.totalSize.isEmpty ? "" : " · \(download.totalSize)"))
                      .font(.caption)
                      .foregroundStyle(.secondary)
                  } else if download.isDownloading {
                    ProgressView(value: Double(download.progress))
                      .progressViewStyle(.linear)
                      .tint(themeState.accentColor)
                  } else {
                    Text("Queued")
                      .font(.caption)
                      .foregroundStyle(.secondary)
                  }
                }
              }
              .contentShape(Rectangle())
              .onTapGesture {
                if let playable = download.element as? AbstractPlayable {
                  EntityActionCoordinator.play(container: playable, playerState: playerState)
                }
              }
              .swipeActions(edge: .trailing) {
                if download.error != nil {
                  Button {
                    download.reset()
                    appDelegate.storage.main.saveContext()
                    downloadManager.start()
                  } label: {
                    Label("Retry", systemImage: "arrow.clockwise")
                  }
                  .tint(themeState.accentColor)
                }
              }
            }
          }
        }
        .listStyle(.plain)
      }
    }
    .navigationTitle("Downloads")
    .toolbar {
      ToolbarItem(placement: .topBarTrailing) {
        Menu {
          Button {
            downloadManager.clearFinishedDownloads()
          } label: {
            Label("Clear Finished", systemImage: "checkmark.circle")
          }
          Button {
            downloadManager.resetFailedDownloads()
          } label: {
            Label("Retry Failed", systemImage: "arrow.clockwise")
          }
          Button(role: .destructive) {
            downloadManager.cancelDownloads()
          } label: {
            Label("Cancel All", systemImage: "xmark.circle")
          }
        } label: {
          Image(systemName: "ellipsis.circle")
        }
      }
    }
    .onAppear {
      if frc == nil {
        let controller = DownloadsFetchedResultsController(
          coreDataCompanion: appDelegate.storage.main,
          account: account,
          isGroupedInAlphabeticSections: false
        )
        frc = controller
        observer.attach(to: controller, fetchImmediately: true)
      }
      refreshCacheSize()
    }
    .onChange(of: observer.revision) { _, _ in
      refreshCacheSize()
    }
  }

  private func refreshCacheSize() {
    let bytes = CacheFileManager.shared.getPlayableCacheSize(for: account.info)
    cacheSizeText = bytes > 0 ? bytes.asByteString : ""
  }

  private func summaryBadge(title: String, value: String, color: Color) -> some View {
    VStack(alignment: .leading, spacing: 2) {
      Text(title)
        .font(.caption2)
        .foregroundStyle(.secondary)
      Text(value)
        .font(.subheadline.weight(.semibold).monospacedDigit())
        .foregroundStyle(color)
    }
  }
}
