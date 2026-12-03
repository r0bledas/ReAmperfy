//
//  StarRatingPickerView.swift
//  Amperfy
//
//  Created by ReAmperfy on 2026-12-03.
//
//  This program is free software: you can redistribute it and/or modify
//  it under the terms of the GNU General Public License as published by
//  the Free Software Foundation, either version 3 of the License, or
//  (at your option) any later version.
//

import SwiftUI

struct StarRatingPickerView: View {
  let rating: Int
  let onSelect: (Int) -> ()

  var body: some View {
    HStack(spacing: 8) {
      ForEach(1 ... 5, id: \.self) { star in
        Button {
          onSelect(star == rating ? 0 : star)
        } label: {
          Image(systemName: star <= rating ? "star.fill" : "star")
            .font(.subheadline)
            .foregroundStyle(star <= rating ? Color.orange : Color.secondary)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(star) \(star == 1 ? "Star" : "Stars")")
      }
    }
  }
}
