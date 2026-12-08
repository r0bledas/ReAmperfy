//
//  LibraryRootView.swift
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

// MARK: - LibraryRootView

struct LibraryRootView: View {
  let account: Account

  @Environment(AppCoordinator.self)
  private var coordinator
  @Environment(AppThemeState.self)
  private var themeState

  @State
  private var newestAlbumsObserver = FetchedResultsObserver<AlbumMO>()
  @State
  private var newestAlbumsFRC: AlbumFetchedResultsController?
  @State
  private var isShowingEditor = false

  private var visibleCategories: [LibraryDisplayType] {
    themeState.libraryDisplaySettings.inUse
  }

  var body: some View {
    List {
      Section {
        ForEach(visibleCategories, id: \.self) { category in
          Button {
            coordinator.navigate(to: .libraryCategory(category))
          } label: {
            HStack {
              Label {
                Text(category.displayName)
                  .font(.body)
                  .foregroundStyle(.primary)
              } icon: {
                Image(uiImage: category.image)
                  .renderingMode(.template)
                  .foregroundStyle(themeState.accentColor)
              }
              Spacer()
              Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.tertiary)
            }
            .contentShape(Rectangle())
          }
          .buttonStyle(.plain)
        }
      }

      if !newestAlbumsObserver.objects.isEmpty {
        Section("Recently Added") {
          let albums = newestAlbumsObserver.objects.prefix(12).map { Album(managedObject: $0) }
          LazyVGrid(
            columns: [GridItem(.adaptive(minimum: 150, maximum: 220), spacing: 14)],
            spacing: 16
          ) {
            ForEach(albums, id: \.managedObject.objectID) { album in
              MediaCardView(container: album)
                .onTapGesture {
                  coordinator.navigate(to: .album(album.managedObject.objectID))
                }
            }
          }
          .padding(.vertical, 6)
          .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
          .listRowBackground(Color.clear)
          .listRowSeparator(.hidden)
        }
      }
    }
    .listStyle(.plain)
    .navigationTitle("Library")
    .toolbar {
      ToolbarItem(placement: .topBarLeading) {
        AccountToolbarButton()
      }
      ToolbarItemGroup(placement: .topBarTrailing) {
        SyncLibraryToolbarButton()
        Button {
          AppHaptics.tap()
          isShowingEditor = true
        } label: {
          Image(systemName: "pencil")
        }
        .accessibilityLabel("Edit Library")
      }
    }
    .sheet(isPresented: $isShowingEditor) {
      LibrarySectionsEditorSheet(
        settings: themeState.libraryDisplaySettings
      ) { updated in
        appDelegate.storage.settings.accounts.updateSetting(account.info) { accountSettings in
          accountSettings.libraryDisplaySettings = updated
        }
        themeState.refreshFromStorage()
        NotificationCenter.default.post(name: .LibraryItemsChanged, object: nil)
      }
    }
    .onAppear {
      if newestAlbumsFRC == nil {
        attachNewestAlbums()
      }
    }
    .onChange(of: themeState.isOfflineMode) { _, _ in
      newestAlbumsFRC?.search(
        searchText: "",
        onlyCached: themeState.isOfflineMode,
        displayFilter: .newest
      )
      newestAlbumsObserver.syncFromController()
    }
  }

  private func attachNewestAlbums() {
    let frc = AlbumFetchedResultsController(
      coreDataCompanion: appDelegate.storage.main,
      account: account,
      sortType: .newest,
      isGroupedInAlphabeticSections: false,
      fetchLimit: 12
    )
    newestAlbumsFRC = frc
    newestAlbumsObserver.attach(to: frc, fetchImmediately: false)
    frc.search(searchText: "", onlyCached: themeState.isOfflineMode, displayFilter: .newest)
    newestAlbumsObserver.syncFromController()
  }
}

// MARK: - LibrarySectionsEditorSheet

struct LibrarySectionsEditorSheet: View {
  @State
  private var order: [LibraryDisplayType]
  @State
  private var inUse: Set<LibraryDisplayType>
  let onSave: (LibraryDisplaySettings) -> ()

  @Environment(\.dismiss)
  private var dismiss

  init(settings: LibraryDisplaySettings, onSave: @escaping (LibraryDisplaySettings) -> ()) {
    self._order = State(initialValue: settings.order)
    self._inUse = State(initialValue: Set(settings.inUse))
    self.onSave = onSave
  }

  var body: some View {
    NavigationStack {
      List {
        Section {
          ForEach(order, id: \.self) { item in
            Toggle(isOn: Binding(
              get: { inUse.contains(item) },
              set: { isOn in
                if isOn {
                  inUse.insert(item)
                } else {
                  inUse.remove(item)
                }
              }
            )) {
              Label {
                Text(item.displayName)
              } icon: {
                Image(uiImage: item.image)
                  .renderingMode(.template)
              }
            }
          }
          .onMove { from, to in
            order.move(fromOffsets: from, toOffset: to)
          }
        } footer: {
          Text("Choose which library categories are shown and drag to reorder.")
        }
      }
      .environment(\.editMode, .constant(.active))
      .navigationTitle("Edit Library")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("Cancel") {
            dismiss()
          }
        }
        ToolbarItem(placement: .confirmationAction) {
          Button("Done") {
            onSave(LibraryDisplaySettings(order: order, inUse: inUse))
            dismiss()
          }
        }
      }
    }
  }
}
