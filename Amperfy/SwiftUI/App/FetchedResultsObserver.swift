//
//  FetchedResultsObserver.swift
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
import Foundation
import Observation

// MARK: - FRCDelegateBridge

/// Non-generic `NSObject` delegate bridge so `FetchedResultsObserver<MO>` avoids
/// `@objc` protocol conformance on a generic class.
@MainActor
private final class FRCDelegateBridge: NSObject, @preconcurrency NSFetchedResultsControllerDelegate {
  var onDidChange: (@MainActor () -> ())?

  func controllerDidChangeContent(_ controller: NSFetchedResultsController<NSFetchRequestResult>) {
    MainActor.assumeIsolated {
      onDidChange?()
    }
  }
}

// MARK: - FetchedResultsObserver

/// Bridges any `BasicFetchedResultsController<MO>` to SwiftUI `@Observable` state,
/// coalescing rapid CoreData bursts during syncs so lists stay smooth.
@MainActor
@Observable
final class FetchedResultsObserver<MO: NSManagedObject> {
  struct SectionSnapshot: Identifiable {
    let id: String
    let title: String
    let objects: [MO]
  }

  @ObservationIgnored
  private let delegateBridge = FRCDelegateBridge()
  @ObservationIgnored
  private var controller: BasicFetchedResultsController<MO>?
  @ObservationIgnored
  private var debounceTask: Task<(), Never>?

  private(set) var objects: [MO] = []
  private(set) var sections: [SectionSnapshot] = []
  private(set) var revision = 0

  init() {
    delegateBridge.onDidChange = { [weak self] in
      self?.scheduleSync()
    }
  }

  func attach(to controller: BasicFetchedResultsController<MO>, fetchImmediately: Bool = true) {
    self.controller?.delegate = nil
    self.controller = controller
    controller.delegate = delegateBridge
    if fetchImmediately {
      controller.fetch()
    }
    syncFromController()
  }

  func detach() {
    debounceTask?.cancel()
    debounceTask = nil
    controller?.delegate = nil
    controller = nil
  }

  func syncFromController() {
    guard let controller else {
      objects = []
      sections = []
      return
    }
    objects = controller.fetchedObjects ?? []
    if let frcSections = controller.sections {
      sections = frcSections.enumerated().map { idx, sectionInfo in
        let items = (sectionInfo.objects as? [MO]) ?? []
        let title = controller.titleForHeader(inSection: idx) ?? sectionInfo.name
        return SectionSnapshot(id: "\(idx)-\(title)", title: title, objects: items)
      }
    } else {
      sections = []
    }
    revision &+= 1
  }

  private func scheduleSync() {
    debounceTask?.cancel()
    debounceTask = Task { @MainActor [weak self] in
      try? await Task.sleep(for: .milliseconds(50))
      guard !Task.isCancelled else { return }
      self?.syncFromController()
    }
  }
}
