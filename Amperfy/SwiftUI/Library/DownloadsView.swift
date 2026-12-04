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
import Observation
import SwiftUI
import UIKit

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

// MARK: - DownloadMonitorState

@MainActor
@Observable
final class DownloadMonitorState {
  let account: Account
  let observer = FetchedResultsObserver<DownloadMO>()
  private var frc: DownloadsFetchedResultsController?

  private(set) var cacheSizeBytes: Int64 = 0
  private(set) var speedBytesPerSecond: Double = 0
  private(set) var avgSecondsPerItem: Double = 0

  private var lastSampleDate: Date?
  private var lastSampleBytes: Int64 = 0
  private var lastCompletedCount = 0
  private var sessionStartDate: Date?
  private var sessionStartCompleted = 0

  init(account: Account) {
    self.account = account
    let appDel = UIApplication.shared.delegate as! AppDelegate
    let controller = DownloadsFetchedResultsController(
      coreDataCompanion: appDel.storage.main,
      account: account,
      isGroupedInAlphabeticSections: false
    )
    self.frc = controller
    observer.attach(to: controller, fetchImmediately: true)
    let initialBytes = CacheFileManager.shared.getPlayableCacheSize(for: account.info)
    self.cacheSizeBytes = initialBytes
    self.lastSampleBytes = initialBytes
    self.lastSampleDate = Date()
    self.lastCompletedCount = completedCount
  }

  var downloads: [Download] {
    observer.objects.map { Download(managedObject: $0) }
  }

  var activeDownloads: [Download] {
    downloads.filter { !$0.isFinishedSuccessfully && $0.error == nil }
  }

  var currentlyDownloading: Download? {
    activeDownloads.first(where: { $0.isDownloading }) ?? activeDownloads.first
  }

  var completedCount: Int {
    downloads.filter { $0.isFinishedSuccessfully }.count
  }

  var failedCount: Int {
    downloads.filter { $0.error != nil }.count
  }

  var totalCount: Int {
    downloads.count
  }

  var overallProgress: Double {
    guard totalCount > 0 else { return 0 }
    let currentFrac = Double(currentlyDownloading?.progress ?? 0)
    return min(max((Double(completedCount) + currentFrac) / Double(totalCount), 0), 1)
  }

  var speedText: String {
    guard !activeDownloads.isEmpty else { return "–" }
    guard speedBytesPerSecond > 1024 else { return "Measuring…" }
    return "\(Int64(speedBytesPerSecond).asByteString)/s"
  }

  var etaText: String {
    let remaining = activeDownloads.count
    guard remaining > 0 else { return "Done" }
    guard avgSecondsPerItem > 0.05 else { return "Estimating…" }
    let totalSeconds = Int(Double(remaining) * avgSecondsPerItem)
    if totalSeconds < 60 {
      return "~\(max(totalSeconds, 1))s"
    } else if totalSeconds < 3600 {
      let mins = totalSeconds / 60
      let secs = totalSeconds % 60
      return "~\(mins)m \(secs)s"
    } else {
      let hrs = totalSeconds / 3600
      let mins = (totalSeconds % 3600) / 60
      return "~\(hrs)h \(mins)m"
    }
  }

  var cacheSizeText: String {
    cacheSizeBytes > 0 ? cacheSizeBytes.asByteString : "0 MB"
  }

  func tick() {
    let now = Date()
    let bytes = CacheFileManager.shared.getPlayableCacheSize(for: account.info)
    cacheSizeBytes = bytes

    if let lastDate = lastSampleDate {
      let dt = now.timeIntervalSince(lastDate)
      if dt >= 0.5 {
        let deltaBytes = max(bytes - lastSampleBytes, 0)
        let instantSpeed = Double(deltaBytes) / dt
        if activeDownloads.isEmpty {
          speedBytesPerSecond = 0
        } else if speedBytesPerSecond <= 0 {
          speedBytesPerSecond = instantSpeed
        } else {
          speedBytesPerSecond = speedBytesPerSecond * 0.65 + instantSpeed * 0.35
        }
        lastSampleDate = now
        lastSampleBytes = bytes
      }
    } else {
      lastSampleDate = now
      lastSampleBytes = bytes
    }

    let done = completedCount
    if activeDownloads.isEmpty {
      sessionStartDate = nil
      avgSecondsPerItem = 0
    } else {
      if sessionStartDate == nil || done < sessionStartCompleted {
        sessionStartDate = now
        sessionStartCompleted = done
      }
      let finishedInSession = done - sessionStartCompleted
      if finishedInSession >= 1, let start = sessionStartDate {
        let elapsed = now.timeIntervalSince(start)
        if elapsed > 0.5 {
          avgSecondsPerItem = elapsed / Double(finishedInSession)
        }
      }
    }
    lastCompletedCount = done
  }
}

// MARK: - DownloadMonitorPreviewCard

struct DownloadMonitorPreviewCard: View {
  let account: Account
  let onOpenDetails: () -> ()

  @Environment(AppThemeState.self)
  private var themeState
  @State
  private var monitor: DownloadMonitorState?

  var body: some View {
    Group {
      if let monitor, monitor.totalCount > 0 {
        Button(action: onOpenDetails) {
          VStack(alignment: .leading, spacing: 10) {
            HStack {
              HStack(spacing: 6) {
                Image(systemName: monitor.activeDownloads.isEmpty ? "checkmark.circle.fill" : "arrow.down.circle.fill")
                  .foregroundStyle(monitor.activeDownloads.isEmpty ? Color.green : themeState.accentColor)
                Text(monitor.activeDownloads.isEmpty ? "Downloads Complete" : "Downloading Library")
                  .font(.subheadline.weight(.semibold))
                  .foregroundStyle(.primary)
              }

              Spacer()

              Text("\(Int(monitor.overallProgress * 100))%")
                .font(.caption.weight(.semibold).monospacedDigit())
                .foregroundStyle(.secondary)

              Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.tertiary)
            }

            ProgressView(value: monitor.overallProgress)
              .progressViewStyle(.linear)
              .tint(monitor.activeDownloads.isEmpty ? Color.green : themeState.accentColor)

            if let current = monitor.currentlyDownloading {
              HStack(spacing: 6) {
                ProgressView()
                  .controlSize(.mini)
                Text(current.title)
                  .font(.caption)
                  .foregroundStyle(.secondary)
                  .lineLimit(1)
              }
            }

            HStack(spacing: 14) {
              miniStat(label: "Progress", value: "\(monitor.completedCount)/\(monitor.totalCount)")
              miniStat(label: "Speed", value: monitor.speedText)
              miniStat(label: "ETA", value: monitor.etaText)
              Spacer()
              miniStat(label: "Cache", value: monitor.cacheSizeText)
            }
          }
          .padding(.vertical, 6)
          .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
      }
    }
    .task {
      if monitor == nil {
        monitor = DownloadMonitorState(account: account)
      }
      while !Task.isCancelled {
        monitor?.tick()
        try? await Task.sleep(for: .seconds(1))
      }
    }
  }

  private func miniStat(label: String, value: String) -> some View {
    VStack(alignment: .leading, spacing: 1) {
      Text(label)
        .font(.caption2)
        .foregroundStyle(.tertiary)
      Text(value)
        .font(.caption.weight(.semibold).monospacedDigit())
        .foregroundStyle(.primary)
    }
  }
}

// MARK: - DownloadMonitorSheet

struct DownloadMonitorSheet: View {
  let account: Account

  enum FilterTab: String, CaseIterable, Identifiable {
    case all = "All"
    case active = "Active"
    case done = "Done"
    case failed = "Failed"

    var id: String { rawValue }
  }

  @Environment(PlayerState.self)
  private var playerState
  @Environment(AppThemeState.self)
  private var themeState
  @Environment(\.dismiss)
  private var dismiss

  @State
  private var monitor: DownloadMonitorState?
  @State
  private var selectedTab: FilterTab = .all

  private var downloadManager: DownloadManageable {
    appDelegate.getMeta(account.info).playableDownloadManager
  }

  private func filteredDownloads(from monitor: DownloadMonitorState) -> [Download] {
    switch selectedTab {
    case .all:
      return monitor.downloads
    case .active:
      return monitor.activeDownloads
    case .done:
      return monitor.downloads.filter { $0.isFinishedSuccessfully }
    case .failed:
      return monitor.downloads.filter { $0.error != nil }
    }
  }

  var body: some View {
    NavigationStack {
      Group {
        if let monitor {
          let items = filteredDownloads(from: monitor)
          List {
            Section {
              VStack(alignment: .leading, spacing: 14) {
                HStack {
                  VStack(alignment: .leading, spacing: 2) {
                    Text(monitor.activeDownloads.isEmpty ? "All Downloads Complete" : "Downloading")
                      .font(.headline)
                    Text("\(monitor.completedCount) of \(monitor.totalCount) items downloaded")
                      .font(.caption)
                      .foregroundStyle(.secondary)
                  }
                  Spacer()
                  Text("\(Int(monitor.overallProgress * 100))%")
                    .font(.title3.bold().monospacedDigit())
                    .foregroundStyle(monitor.activeDownloads.isEmpty ? Color.green : themeState.accentColor)
                }

                ProgressView(value: monitor.overallProgress)
                  .progressViewStyle(.linear)
                  .tint(monitor.activeDownloads.isEmpty ? Color.green : themeState.accentColor)

                if let current = monitor.currentlyDownloading {
                  HStack(spacing: 10) {
                    if let playable = current.element as? AbstractPlayable {
                      EntityArtworkView(entity: playable, cornerRadius: 6)
                        .frame(width: 40, height: 40)
                    }
                    VStack(alignment: .leading, spacing: 3) {
                      Text("Now Downloading")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(themeState.accentColor)
                      Text(current.title)
                        .font(.subheadline.weight(.medium))
                        .lineLimit(1)
                      ProgressView(value: Double(current.progress))
                        .progressViewStyle(.linear)
                        .tint(themeState.accentColor)
                    }
                  }
                  .padding(10)
                  .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }

                HStack(spacing: 12) {
                  statTile(title: "Speed", value: monitor.speedText, icon: "speedometer")
                  statTile(title: "ETA", value: monitor.etaText, icon: "clock")
                  statTile(title: "Cache", value: monitor.cacheSizeText, icon: "internaldrive")
                }
              }
              .padding(.vertical, 4)
            }

            Section {
              Picker("Filter", selection: $selectedTab) {
                ForEach(FilterTab.allCases) { tab in
                  Text(tabLabel(tab, monitor: monitor)).tag(tab)
                }
              }
              .pickerStyle(.segmented)
              .listRowBackground(Color.clear)
              .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
            }

            if items.isEmpty {
              ContentUnavailableView {
                Label("No \(selectedTab.rawValue) Downloads", systemImage: "arrow.down.circle")
              } description: {
                Text("Items in this category will appear here.")
              }
              .listRowSeparator(.hidden)
            } else {
              Section {
                ForEach(items, id: \.managedObject.objectID) { download in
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
                        HStack(spacing: 8) {
                          ProgressView(value: Double(download.progress))
                            .progressViewStyle(.linear)
                            .tint(themeState.accentColor)
                          Text("\(Int(download.progress * 100))%")
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.secondary)
                        }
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
          }
          .listStyle(.insetGrouped)
        } else {
          ProgressView()
        }
      }
      .navigationTitle("Download Details")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Menu {
            Button {
              downloadManager.start()
            } label: {
              Label("Resume Downloads", systemImage: "play.circle")
            }
            Button {
              downloadManager.resetFailedDownloads()
            } label: {
              Label("Retry Failed", systemImage: "arrow.clockwise")
            }
            Button {
              downloadManager.clearFinishedDownloads()
            } label: {
              Label("Clear Finished", systemImage: "checkmark.circle")
            }
            Divider()
            Button(role: .destructive) {
              downloadManager.cancelDownloads()
            } label: {
              Label("Cancel All", systemImage: "xmark.circle")
            }
          } label: {
            Image(systemName: "ellipsis.circle")
          }
        }
        ToolbarItem(placement: .confirmationAction) {
          Button("Done") { dismiss() }
        }
      }
    }
    .task {
      if monitor == nil {
        monitor = DownloadMonitorState(account: account)
      }
      while !Task.isCancelled {
        monitor?.tick()
        try? await Task.sleep(for: .seconds(1))
      }
    }
  }

  private func tabLabel(_ tab: FilterTab, monitor: DownloadMonitorState) -> String {
    switch tab {
    case .all: return "All (\(monitor.totalCount))"
    case .active: return "Active (\(monitor.activeDownloads.count))"
    case .done: return "Done (\(monitor.completedCount))"
    case .failed: return "Failed (\(monitor.failedCount))"
    }
  }

  private func statTile(title: String, value: String, icon: String) -> some View {
    VStack(alignment: .leading, spacing: 4) {
      Label(title, systemImage: icon)
        .font(.caption2)
        .foregroundStyle(.secondary)
      Text(value)
        .font(.subheadline.weight(.semibold).monospacedDigit())
        .lineLimit(1)
        .minimumScaleFactor(0.8)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(10)
    .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
  }
}
