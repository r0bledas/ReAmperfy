//
//  RefreshCoordinator.swift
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
import Foundation
import Observation
import UIKit

/// Coordinates automatic on-appear remote refreshes so views don't spam the server
/// or trigger redundant CoreData reloads on every tab switch or back navigation.
@MainActor
final class RefreshCoordinator {
  static let shared = RefreshCoordinator()

  private var lastRefresh: [String: Date] = [:]
  private var inFlight: Set<String> = []

  func refreshIfNeeded(
    key: String,
    cooldown: TimeInterval = 90,
    force: Bool = false,
    operation: @escaping @MainActor () async -> ()
  ) async {
    guard !inFlight.contains(key) else { return }
    if !force, let last = lastRefresh[key], Date().timeIntervalSince(last) < cooldown {
      return
    }
    inFlight.insert(key)
    defer { inFlight.remove(key) }
    await operation()
    lastRefresh[key] = Date()
  }

  func invalidate(key: String) {
    lastRefresh.removeValue(forKey: key)
  }

  func invalidateAll() {
    lastRefresh.removeAll()
  }
}

// MARK: - LibraryResyncManager

/// Runs a full library sync in the background without interrupting playback or taking over the UI.
@MainActor
@Observable
final class LibraryResyncManager {
  static let shared = LibraryResyncManager()

  private(set) var isSyncing = false
  private(set) var statusText = ""

  private var syncTask: Task<(), Never>?

  func startResync(for accountInfo: AccountInfo?) {
    guard let accountInfo = accountInfo ?? AmperKit.shared.storage.settings.accounts.active else {
      return
    }
    guard AmperKit.shared.storage.settings.user.isOnlineMode else {
      NoticeCenter.shared.show(
        title: "Offline Mode",
        subtitle: "Go online to sync your library.",
        systemImage: "wifi.slash",
        style: .info
      )
      return
    }
    guard !isSyncing else { return }

    isSyncing = true
    statusText = "Syncing library…"
    NoticeCenter.shared.show(
      title: "Syncing Library",
      subtitle: "Updating in the background…",
      systemImage: "arrow.triangle.2.circlepath",
      style: .info
    )

    let appDelegate = UIApplication.shared.delegate as! AppDelegate
    syncTask = Task { @MainActor in
      defer {
        self.isSyncing = false
        self.statusText = ""
        self.syncTask = nil
      }

      appDelegate.storage.settings.accounts.updateSetting(accountInfo) {
        $0.clearInitialSyncCheckpoint()
      }

      let meta = appDelegate.getMeta(accountInfo)
      do {
        try await meta.librarySyncer.syncInitial(statusNotifyier: nil)
        meta.backgroundLibrarySyncer.start()
        RefreshCoordinator.shared.invalidateAll()
        NotificationCenter.default.post(name: .LibraryItemsChanged, object: nil)
        AppThemeState.shared?.notifyEntityMutation()
        NoticeCenter.shared.show(
          title: "Library Synced",
          subtitle: "Your library is up to date.",
          systemImage: "checkmark.circle.fill",
          style: .success
        )
      } catch {
        appDelegate.eventLogger.report(topic: "Library Sync", error: error, displayPopup: false)
        NoticeCenter.shared.show(
          title: "Sync Failed",
          subtitle: error.localizedDescription,
          systemImage: "exclamationmark.triangle.fill",
          style: .error
        )
      }
    }
  }
}
