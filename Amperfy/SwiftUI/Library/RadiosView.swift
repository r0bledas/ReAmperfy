//
//  RadiosView.swift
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

struct RadiosView: View {
  let account: Account

  @State
  private var observer = FetchedResultsObserver<RadioMO>()
  @State
  private var frc: RadiosFetchedResultsController?
  @State
  private var searchText = ""

  private var radios: [Radio] {
    observer.objects.map { Radio(managedObject: $0) }
  }

  var body: some View {
    Group {
      if radios.isEmpty {
        ContentUnavailableView {
          Label("No Radios", systemImage: "dot.radiowaves.left.and.right")
        } description: {
          Text("No internet radio stations configured on your server.")
        } actions: {
          if searchText.isEmpty, appDelegate.storage.settings.user.isOnlineMode {
            Button("Refresh") {
              Task { await syncRadios(force: true) }
            }
            .buttonStyle(.bordered)
          }
        }
      } else {
        List {
          ForEach(radios, id: \.managedObject.objectID) { radio in
            RadioRowView(radio: radio)
          }
        }
        .listStyle(.plain)
        .refreshable {
          await syncRadios(force: true)
        }
      }
    }
    .navigationTitle("Radios")
    .alwaysVisibleSearchable(text: $searchText, prompt: "Search...")
    .onAppear {
      if frc == nil {
        let controller = RadiosFetchedResultsController(
          coreDataCompanion: appDelegate.storage.main,
          account: account,
          isGroupedInAlphabeticSections: false
        )
        frc = controller
        observer.attach(to: controller, fetchImmediately: true)
      }
    }
    .task {
      await syncRadios(force: false)
    }
    .onChange(of: searchText) { _, newValue in
      frc?.search(searchText: newValue)
      observer.syncFromController()
    }
  }

  private func syncRadios(force: Bool) async {
    guard appDelegate.storage.settings.user.isOnlineMode else { return }
    let key = "radios-\(account.info.ident)"
    await RefreshCoordinator.shared.refreshIfNeeded(key: key, cooldown: 90, force: force) {
      do {
        try await appDelegate.getMeta(account.info).librarySyncer.syncRadios()
      } catch {
        appDelegate.eventLogger.report(topic: "Radios Sync", error: error, displayPopup: false)
      }
    }
  }
}
