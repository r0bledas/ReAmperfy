//
//  PlayShuffleActionBar.swift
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

struct PlayShuffleActionBar: View {
  let isPlayEnabled: Bool
  let isShuffleEnabled: Bool
  let onPlay: () -> ()
  let onShuffle: () -> ()

  @Environment(AppThemeState.self)
  private var themeState

  var body: some View {
    HStack(spacing: 12) {
      Button(action: onPlay) {
        Label("Play", systemImage: "play.fill")
          .font(.subheadline.weight(.semibold))
          .frame(maxWidth: .infinity)
          .padding(.vertical, 11)
      }
      .buttonStyle(.borderedProminent)
      .buttonBorderShape(.roundedRectangle(radius: 12))
      .disabled(!isPlayEnabled)

      if themeState.isPlayerShuffleButtonEnabled {
        Button(action: onShuffle) {
          Label("Shuffle", systemImage: "shuffle")
            .font(.subheadline.weight(.semibold))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 11)
        }
        .buttonStyle(.bordered)
        .buttonBorderShape(.roundedRectangle(radius: 12))
        .disabled(!isShuffleEnabled)
      }
    }
  }
}
