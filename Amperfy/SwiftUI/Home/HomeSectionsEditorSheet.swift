//
//  HomeSectionsEditorSheet.swift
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

struct HomeSectionsEditorSheet: View {
  @State
  private var order: [HomeSection]
  @State
  private var visible: Set<HomeSection>
  @State
  private var shortcutOrder: [LibraryDisplayType]
  @State
  private var enabledShortcuts: Set<LibraryDisplayType>
  let onSave: ([HomeSection], [HomeSection], [LibraryDisplayType]) -> ()

  @Environment(\.dismiss)
  private var dismiss

  init(
    initialOrder: [HomeSection],
    initialVisible: [HomeSection],
    initialShortcuts: [LibraryDisplayType],
    onSave: @escaping ([HomeSection], [HomeSection], [LibraryDisplayType]) -> ()
  ) {
    self._order = State(initialValue: initialOrder)
    self._visible = State(initialValue: Set(initialVisible))
    var allShortcuts = initialShortcuts
    for item in LibraryDisplayType.allCases where !allShortcuts.contains(item) {
      allShortcuts.append(item)
    }
    self._shortcutOrder = State(initialValue: allShortcuts)
    self._enabledShortcuts = State(initialValue: Set(initialShortcuts))
    self.onSave = onSave
  }

  var body: some View {
    NavigationStack {
      List {
        Section {
          ForEach(shortcutOrder, id: \.self) { item in
            Toggle(
              isOn: Binding(
                get: { enabledShortcuts.contains(item) },
                set: { isOn in
                  if isOn {
                    enabledShortcuts.insert(item)
                  } else {
                    enabledShortcuts.remove(item)
                  }
                }
              )
            ) {
              Label {
                Text(item.displayName)
              } icon: {
                Image(uiImage: item.image)
                  .renderingMode(.template)
              }
            }
          }
          .onMove { from, to in
            shortcutOrder.move(fromOffsets: from, toOffset: to)
          }
        } header: {
          Text("Quick Shortcuts")
        } footer: {
          Text("Add one-tap wide shortcut buttons (like Songs or Playlists) at the top of Home.")
        }

        Section {
          ForEach(order, id: \.self) { section in
            Toggle(
              section.title,
              isOn: Binding(
                get: { visible.contains(section) },
                set: { isOn in
                  if isOn {
                    visible.insert(section)
                  } else {
                    visible.remove(section)
                  }
                }
              )
            )
          }
          .onMove { from, to in
            order.move(fromOffsets: from, toOffset: to)
          }
        } header: {
          Text("Home Sections")
        } footer: {
          Text("Toggle sections on or off and drag to reorder them.")
        }
      }
      .environment(\.editMode, .constant(.active))
      .navigationTitle("Customize Home")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("Cancel") {
            dismiss()
          }
        }
        ToolbarItem(placement: .confirmationAction) {
          Button("Done") {
            let orderedVisible = order.filter { visible.contains($0) }
            let orderedShortcuts = shortcutOrder.filter { enabledShortcuts.contains($0) }
            onSave(order, orderedVisible, orderedShortcuts)
            dismiss()
          }
        }
      }
    }
  }
}
