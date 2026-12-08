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
      Button {
        AppHaptics.tap()
        onPlay()
      } label: {
        Label("Play", systemImage: "play.fill")
          .font(.subheadline.weight(.semibold))
          .foregroundStyle(.white)
          .frame(maxWidth: .infinity)
          .padding(.vertical, 12)
          .background(
            themeState.accentColor,
            in: RoundedRectangle(cornerRadius: 12, style: .continuous)
          )
      }
      .buttonStyle(.plain)
      .opacity(isPlayEnabled ? 1.0 : 0.45)
      .disabled(!isPlayEnabled)

      if themeState.isPlayerShuffleButtonEnabled {
        Button {
          AppHaptics.tap()
          onShuffle()
        } label: {
          Label("Shuffle", systemImage: "shuffle")
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(themeState.accentColor)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(
              themeState.accentColor.opacity(0.14),
              in: RoundedRectangle(cornerRadius: 12, style: .continuous)
            )
        }
        .buttonStyle(.plain)
        .opacity(isShuffleEnabled ? 1.0 : 0.45)
        .disabled(!isShuffleEnabled)
      }
    }
  }
}
