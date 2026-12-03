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

import Foundation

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
