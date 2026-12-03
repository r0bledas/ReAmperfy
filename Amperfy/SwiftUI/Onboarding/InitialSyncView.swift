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
        finishSync()
      } catch {
        guard !syncFinished else { return }
        appDelegate.eventLogger.report(topic: "Initial Sync", error: error, displayPopup: false)
        appDelegate.storage.settings.accounts.updateSetting(account.info) { accountSettings in
          accountSettings.initialSyncCompletionStatus = .aborted
        }
        finishSync()
      }
    }
  }

  func skipSync() {
    syncTask?.cancel()
    appDelegate.storage.settings.accounts.updateSetting(account.info) { accountSettings in
      accountSettings.initialSyncCompletionStatus = .skipped
      accountSettings.clearInitialSyncCheckpoint()
    }
    finishSync(cancelledSyncTask: syncTask)
  }

  private func finishSync(cancelledSyncTask: Task<(), Never>? = nil) {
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
    coordinator.transitionToMain(account: account)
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
}
