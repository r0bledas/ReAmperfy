//
//  MediaCardView.swift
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

struct MediaCardView: View {
  let container: PlayableContainable
  var width: CGFloat? = nil

  private var isArtist: Bool {
    container is Artist
  }

  var body: some View {
    VStack(alignment: isArtist ? .center : .leading, spacing: 6) {
      EntityArtworkView(container: container, cornerRadius: 10, isCircular: isArtist)
        .frame(width: width, height: width)

      VStack(alignment: isArtist ? .center : .leading, spacing: 1) {
        Text(container.name)
          .font(.subheadline.weight(.medium))
          .foregroundStyle(.primary)
          .lineLimit(1)
          .multilineTextAlignment(isArtist ? .center : .leading)

        if let subtitle = container.subtitle, !subtitle.isEmpty {
          Text(subtitle)
            .font(.caption)
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .multilineTextAlignment(isArtist ? .center : .leading)
        }
      }
      .frame(maxWidth: width ?? .infinity, alignment: isArtist ? .center : .leading)
    }
    .contentShape(Rectangle())
    .entityContextMenu(for: container)
  }
}
