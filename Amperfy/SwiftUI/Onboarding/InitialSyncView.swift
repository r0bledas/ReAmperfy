//
//  InitialSyncView.swift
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
import os
import SwiftUI
import UIKit

// MARK: - InitialSyncViewModel

@MainActor
@Observable
final class InitialSyncViewModel {
  var statusText = "Preparing library sync…"
  var progress: Double = 0.0
  var isIndeterminate = true
  var isSkipAlertPresented = false
  var isShowingOfflineChoice = false
  var syncedSongCount = 0
  var syncedAlbumCount = 0
  var wantsFullDownload = false

  private var syncTask: Task<(), Never>?
  private var syncFinished = false
  private let account: Account
  private let coordinator: AppCoordinator

  private var appDelegate: AppDelegate {
    UIApplication.shared.delegate as! AppDelegate
  }

  init(account: Account, coordinator: AppCoordinator) {
    self.account = account
    self.coordinator = coordinator
  }

  func startIfNeeded() {
    guard syncTask == nil else { return }
    appDelegate.isKeepScreenAlive = true

    let bridge = SyncCallbacksBridge(
      onStarted: { [weak self] type, totalCount in
        self?.handleSyncStarted(ofType: type, totalCount: totalCount)
      },
      onProgress: { [weak self] progress in
        self?.progress = progress
      }
    )

    syncTask = Task { @MainActor in
      appDelegate.eventLogger.supressAlerts = true
      let isResumingSync = appDelegate.storage.settings.accounts
        .getSetting(account.info).read.isInitialSyncResumable

      if !isResumingSync {
        if appDelegate.storage.settings.accounts.allAccounts.count <= 1 {
          appDelegate.storage.settings.app.isLibrarySynced = false
        }
        appDelegate.storage.settings.accounts.updateSetting(account.info) {
          $0.clearInitialSyncCheckpoint()
        }
        appDelegate.storage.main.library.cleanStorageOfObsoleteAccountEntries(account: account)
      }

      appDelegate.storage.settings.accounts.updateSetting(account.info) { accountSettings in
        accountSettings.initialSyncCompletionStatus = .aborted
      }

      do {
        try await appDelegate.getMeta(account.info).librarySyncer
          .syncInitial(statusNotifyier: bridge)
        guard !syncFinished else { return }
        appDelegate.storage.settings.accounts.updateSetting(account.info) { accountSettings in
          accountSettings.initialSyncCompletionStatus = .completed
        }
        finishSync(promptOfflineDownload: true)
      } catch {
        guard !syncFinished else { return }
        appDelegate.eventLogger.report(topic: "Initial Sync", error: error, displayPopup: false)
        appDelegate.storage.settings.accounts.updateSetting(account.info) { accountSettings in
          accountSettings.initialSyncCompletionStatus = .aborted
        }
        finishSync(promptOfflineDownload: false)
      }
    }
  }

  func skipSync() {
    syncTask?.cancel()
    appDelegate.storage.settings.accounts.updateSetting(account.info) { accountSettings in
      accountSettings.initialSyncCompletionStatus = .skipped
      accountSettings.clearInitialSyncCheckpoint()
    }
    finishSync(cancelledSyncTask: syncTask, promptOfflineDownload: false)
  }

  func completeOnboarding(downloadWholeLibrary: Bool) {
    if downloadWholeLibrary {
      let allSongsToDownload = appDelegate.storage.main.library
        .getSongsForCompleteLibraryDownload(for: account)
      let playableDownloadManager = appDelegate.getMeta(account.info).playableDownloadManager
      if !allSongsToDownload.isEmpty {
        playableDownloadManager.download(objects: allSongsToDownload)
        playableDownloadManager.start()
      }
    }
    coordinator.transitionToMain(account: account)
  }

  private func finishSync(
    cancelledSyncTask: Task<(), Never>? = nil,
    promptOfflineDownload: Bool = false
  ) {
    guard !syncFinished else { return }
    syncFinished = true
    statusText = "Done"
    progress = 1.0
    isIndeterminate = false

    appDelegate.storage.settings.app.librarySyncVersion = .newestVersion
    appDelegate.storage.settings.app.isLibrarySynced = true
    appDelegate.startManagerAfterSync()

    if let cancelledSyncTask {
      let account = account
      Task { @MainActor in
        await cancelledSyncTask.value
        guard appDelegate.storage.settings.accounts.active == account.info else { return }
        appDelegate.getMeta(account.info).startManagerAfterSync(player: appDelegate.player)
      }
    } else {
      appDelegate.getMeta(account.info).startManagerAfterSync(player: appDelegate.player)
    }

    appDelegate.isKeepScreenAlive = false
    appDelegate.eventLogger.supressAlerts = false
    appDelegate.setAppTheme(
      color: appDelegate.storage.settings.accounts.getSetting(account.info).read
        .themePreference.asColor
    )

    if promptOfflineDownload {
      syncedSongCount = appDelegate.storage.main.library.getSongCount(for: account)
      syncedAlbumCount = appDelegate.storage.main.library.getAlbumCount(for: account)
      withAnimation(.easeInOut(duration: 0.3)) {
        isShowingOfflineChoice = true
      }
    } else {
      coordinator.transitionToMain(account: account)
    }
  }

  private func handleSyncStarted(ofType type: ParsedObjectType, totalCount: Int) {
    isIndeterminate = totalCount <= 0
    progress = 0.0

    switch type {
    case .artist: statusText = "Syncing artists…"
    case .album: statusText = "Syncing albums…"
    case .song: statusText = "Syncing songs…"
    case .playlist: statusText = "Syncing playlists…"
    case .genre: statusText = "Syncing genres…"
    case .podcast: statusText = "Syncing podcasts…"
    case .cache: statusText = "Applying cache…"
    }
  }
}

// MARK: - SyncCallbacksBridge

private final class SyncCallbacksBridge: SyncCallbacks, Sendable {
  private struct ProgressState: Sendable {
    var currentType: ParsedObjectType = .genre
    var parsedCount = 0
    var totalCount = 1
    var lastBucket = 0
  }

  private let state = OSAllocatedUnfairLock(initialState: ProgressState())
  private let onStarted: @MainActor @Sendable (ParsedObjectType, Int) -> ()
  private let onProgress: @MainActor @Sendable (Double) -> ()

  init(
    onStarted: @escaping @MainActor @Sendable (ParsedObjectType, Int) -> (),
    onProgress: @escaping @MainActor @Sendable (Double) -> ()
  ) {
    self.onStarted = onStarted
    self.onProgress = onProgress
  }

  nonisolated func notifySyncStarted(ofType parsedObjectType: ParsedObjectType, totalCount: Int) {
    state.withLock { s in
      s.currentType = parsedObjectType
      s.parsedCount = 0
      s.totalCount = max(totalCount, 1)
      s.lastBucket = 0
    }
    let callback = onStarted
    Task { @MainActor in
      callback(parsedObjectType, totalCount)
    }
  }

  nonisolated func notifyParsedObject(ofType parsedObjectType: ParsedObjectType) {
    let nextProgress: Double? = state.withLock { s in
      guard s.currentType == parsedObjectType else { return nil }
      s.parsedCount += 1
      let progress = min(Double(s.parsedCount) / Double(s.totalCount), 1.0)
      let bucket = Int(progress * 200)
      guard bucket > s.lastBucket else { return nil }
      s.lastBucket = bucket
      return progress
    }
    guard let nextProgress else { return }
    let callback = onProgress
    Task { @MainActor in
      callback(nextProgress)
    }
  }
}

// MARK: - InitialSyncView

struct InitialSyncView: View {
  let account: Account

  @Environment(AppCoordinator.self)
  private var coordinator
  @Environment(AppThemeState.self)
  private var themeState
  @State
  private var viewModel: InitialSyncViewModel?

  var body: some View {
    Group {
      if let vm = viewModel, vm.isShowingOfflineChoice {
        OfflineLibrarySetupView(
          songCount: vm.syncedSongCount,
          albumCount: vm.syncedAlbumCount,
          wantsFullDownload: Binding(
            get: { vm.wantsFullDownload },
            set: { vm.wantsFullDownload = $0 }
          ),
          onContinue: { downloadAll in
            vm.completeOnboarding(downloadWholeLibrary: downloadAll)
          }
        )
        .transition(.opacity.combined(with: .move(edge: .trailing)))
      } else {
        syncProgressContent
      }
    }
    .task {
      if viewModel == nil {
        let vm = InitialSyncViewModel(account: account, coordinator: coordinator)
        viewModel = vm
        vm.startIfNeeded()
      }
    }
    .alert(
      "Skip Sync?",
      isPresented: Binding(
        get: { viewModel?.isSkipAlertPresented ?? false },
        set: { viewModel?.isSkipAlertPresented = $0 }
      )
    ) {
      Button("Skip", role: .destructive) {
        viewModel?.skipSync()
      }
      Button("Continue Syncing", role: .cancel) {}
    } message: {
      Text("Skipping initial sync leaves your library incomplete. Missing items will sync on demand when you browse or search.")
    }
  }

  private var syncProgressContent: some View {
    VStack(spacing: 28) {
      Spacer()

      Image(systemName: "arrow.triangle.2.circlepath.circle.fill")
        .font(.system(size: 64))
        .foregroundStyle(themeState.accentColor)
        .symbolEffect(.rotate, isActive: true)

      VStack(spacing: 8) {
        Text("Syncing Library")
          .font(.title2.bold())
        Text(viewModel?.statusText ?? "Preparing…")
          .font(.subheadline)
          .foregroundStyle(.secondary)
      }

      if let vm = viewModel {
        VStack(spacing: 8) {
          if vm.isIndeterminate {
            ProgressView()
          } else {
            ProgressView(value: vm.progress)
              .progressViewStyle(.linear)
              .tint(themeState.accentColor)
            Text(String(format: "%.0f%%", vm.progress * 100))
              .font(.caption.monospacedDigit())
              .foregroundStyle(.secondary)
          }
        }
        .frame(maxWidth: 280)
      }

      Spacer()

      Button("Skip Initial Sync") {
        viewModel?.isSkipAlertPresented = true
      }
      .font(.subheadline)
      .foregroundStyle(.secondary)
      .padding(.bottom, 24)
    }
    .padding()
  }
}

// MARK: - OfflineLibrarySetupView

private struct OfflineLibrarySetupView: View {
  let songCount: Int
  let albumCount: Int
  @Binding
  var wantsFullDownload: Bool
  let onContinue: (Bool) -> ()

  @Environment(AppThemeState.self)
  private var themeState

  private var librarySummary: String {
    if songCount > 0, albumCount > 0 {
      return "Your library has \(songCount.formatted()) songs across \(albumCount.formatted()) albums ready to listen to."
    } else if albumCount > 0 {
      return "Your library has \(albumCount.formatted()) albums ready to listen to."
    }
    return "Your music library is synced and ready to listen to."
  }

  var body: some View {
    VStack(spacing: 24) {
      Spacer(minLength: 16)

      ZStack {
        Circle()
          .fill(themeState.accentColor.opacity(0.14))
          .frame(width: 96, height: 96)
        Image(systemName: "arrow.down.circle.fill")
          .font(.system(size: 52))
          .foregroundStyle(themeState.accentColor)
      }

      VStack(spacing: 8) {
        Text("Take Your Library Offline?")
          .font(.title2.bold())
          .multilineTextAlignment(.center)
        Text(librarySummary)
          .font(.subheadline)
          .foregroundStyle(.secondary)
          .multilineTextAlignment(.center)
          .padding(.horizontal, 12)
      }

      VStack(spacing: 12) {
        optionCard(
          title: "Download Entire Library",
          subtitle: "Save all songs to this device in the background for instant offline playback anytime.",
          icon: "arrow.down.to.line.circle.fill",
          isSelected: wantsFullDownload
        ) {
          withAnimation(.easeInOut(duration: 0.18)) {
            wantsFullDownload = true
          }
        }

        optionCard(
          title: "Stream & Download as You Go",
          subtitle: "Keep storage light and download individual albums or playlists whenever you want.",
          icon: "icloud.and.arrow.down.fill",
          isSelected: !wantsFullDownload
        ) {
          withAnimation(.easeInOut(duration: 0.18)) {
            wantsFullDownload = false
          }
        }
      }
      .padding(.top, 4)

      Spacer(minLength: 16)

      VStack(spacing: 10) {
        Button {
          onContinue(wantsFullDownload)
        } label: {
          Text(wantsFullDownload ? "Start Downloading & Continue" : "Continue to Library")
            .font(.headline)
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 15)
            .background(themeState.accentColor, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)

        Text("You can change downloads anytime in Settings → Library.")
          .font(.caption)
          .foregroundStyle(.secondary)
          .multilineTextAlignment(.center)
      }
      .padding(.bottom, 12)
    }
    .padding(.horizontal, 24)
  }

  private func optionCard(
    title: String,
    subtitle: String,
    icon: String,
    isSelected: Bool,
    action: @escaping () -> ()
  ) -> some View {
    Button(action: action) {
      HStack(alignment: .top, spacing: 14) {
        Image(systemName: icon)
          .font(.title2)
          .foregroundStyle(isSelected ? themeState.accentColor : Color.secondary)
          .frame(width: 28, height: 28)
          .padding(.top, 2)

        VStack(alignment: .leading, spacing: 4) {
          Text(title)
            .font(.headline)
            .foregroundStyle(.primary)
          Text(subtitle)
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
        }

        Spacer(minLength: 8)

        Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
          .font(.title3)
          .foregroundStyle(isSelected ? themeState.accentColor : Color.secondary.opacity(0.45))
          .padding(.top, 2)
      }
      .padding(16)
      .background(
        RoundedRectangle(cornerRadius: 16, style: .continuous)
          .fill(isSelected ? themeState.accentColor.opacity(0.10) : Color(.secondarySystemBackground))
      )
      .overlay(
        RoundedRectangle(cornerRadius: 16, style: .continuous)
          .strokeBorder(
            isSelected ? themeState.accentColor : Color.primary.opacity(0.08),
            lineWidth: isSelected ? 1.8 : 0.5
          )
      )
      .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
    .buttonStyle(.plain)
  }
}
