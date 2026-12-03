//
//  LibraryUpdateView.swift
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

// MARK: - LibraryUpdateViewModel

@MainActor
@Observable
final class LibraryUpdateViewModel {
  var statusText = "Updating library database…"
  var progress: Double = 0.0
  var isIndeterminate = true

  private var started = false
  private let coordinator: AppCoordinator

  private var appDelegate: AppDelegate {
    UIApplication.shared.delegate as! AppDelegate
  }

  init(coordinator: AppCoordinator) {
    self.coordinator = coordinator
  }

  func startIfNeeded() {
    guard !started else { return }
    started = true
    appDelegate.isKeepScreenAlive = true
    appDelegate.eventLogger.supressAlerts = true

    let bridge = UpdaterCallbacksBridge(
      onStart: { [weak self] name, total in
        self?.handleStart(name: name, totalCount: total)
      },
      onProgress: { [weak self] nextProgress in
        self?.progress = nextProgress
      }
    )

    Task { @MainActor in
      do {
        try await appDelegate.libraryUpdater.performLibraryUpdateWithStatus(notifier: bridge)
      } catch {
        // Ignore cancellation
      }

      appDelegate.isKeepScreenAlive = false
      appDelegate.eventLogger.supressAlerts = false
      appDelegate.startManagerForNormalOperation()

      if let accountInfo = appDelegate.storage.settings.accounts.active {
        let account = appDelegate.storage.main.library.getAccount(info: accountInfo)
        coordinator.transitionToMain(account: account)
      } else {
        coordinator.transitionToLogin()
      }
    }
  }

  private func handleStart(name: String, totalCount: Int) {
    progress = 0.0
    isIndeterminate = totalCount <= 0
    statusText = name
  }
}

// MARK: - UpdaterCallbacksBridge

private final class UpdaterCallbacksBridge: LibraryUpdaterCallbacks, Sendable {
  private struct TickState: Sendable {
    var tickCount = 0
    var totalTickCount = 1
    var lastBucket = 0
  }

  private let state = OSAllocatedUnfairLock(initialState: TickState())
  private let onStart: @MainActor @Sendable (String, Int) -> ()
  private let onProgress: @MainActor @Sendable (Double) -> ()

  init(
    onStart: @escaping @MainActor @Sendable (String, Int) -> (),
    onProgress: @escaping @MainActor @Sendable (Double) -> ()
  ) {
    self.onStart = onStart
    self.onProgress = onProgress
  }

  nonisolated func startOperation(name: String, totalCount: Int) {
    state.withLock { s in
      s.tickCount = 0
      s.totalTickCount = max(totalCount, 1)
      s.lastBucket = 0
    }
    let callback = onStart
    Task { @MainActor in
      callback(name, totalCount)
    }
  }

  nonisolated func tickOperation() {
    let nextProgress: Double? = state.withLock { s in
      s.tickCount += 1
      let progress = min(Double(s.tickCount) / Double(s.totalTickCount), 1.0)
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

// MARK: - LibraryUpdateView

struct LibraryUpdateView: View {
  @Environment(AppCoordinator.self)
  private var coordinator
  @Environment(AppThemeState.self)
  private var themeState
  @State
  private var viewModel: LibraryUpdateViewModel?

  var body: some View {
    VStack(spacing: 24) {
      Image(systemName: "gearshape.2.fill")
        .font(.system(size: 56))
        .foregroundStyle(themeState.accentColor)

      VStack(spacing: 8) {
        Text("Updating Library")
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
    }
    .padding()
    .task {
      if viewModel == nil {
        let vm = LibraryUpdateViewModel(coordinator: coordinator)
        viewModel = vm
        vm.startIfNeeded()
      }
    }
  }
}
