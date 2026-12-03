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
  let onSave: ([HomeSection], [HomeSection]) -> ()

  @Environment(\.dismiss)
  private var dismiss

  init(
    initialOrder: [HomeSection],
    initialVisible: [HomeSection],
    onSave: @escaping ([HomeSection], [HomeSection]) -> ()
  ) {
    self._order = State(initialValue: initialOrder)
    self._visible = State(initialValue: Set(initialVisible))
    self.onSave = onSave
  }

  var body: some View {
    NavigationStack {
      List {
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
            onSave(order, orderedVisible)
            dismiss()
          }
        }
      }
    }
  }
}
