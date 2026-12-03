//
//  NowPlayingIndicatorView.swift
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

/// Lightweight pure SwiftUI 3-bar playing indicator replacing `VYPlayIndicator`.
struct NowPlayingIndicatorView: View {
  let isPlaying: Bool
  var color: Color = .accentColor

  @Environment(\.accessibilityReduceMotion)
  private var reduceMotion
  @State
  private var animate = false

  var body: some View {
    HStack(alignment: .bottom, spacing: 2) {
      bar(minScale: 0.3, maxScale: 0.9, duration: 0.45, delay: 0.0)
      bar(minScale: 0.4, maxScale: 1.0, duration: 0.38, delay: 0.12)
      bar(minScale: 0.25, maxScale: 0.8, duration: 0.5, delay: 0.24)
    }
    .frame(width: 14, height: 14)
    .onAppear {
      animate = isPlaying && !reduceMotion
    }
    .onChange(of: isPlaying) { _, newValue in
      animate = newValue && !reduceMotion
    }
    .onChange(of: reduceMotion) { _, newValue in
      animate = isPlaying && !newValue
    }
  }

  private func bar(minScale: CGFloat, maxScale: CGFloat, duration: Double, delay: Double) -> some View {
    RoundedRectangle(cornerRadius: 1)
      .fill(color)
      .frame(width: 3, height: 14)
      .scaleEffect(y: animate ? maxScale : minScale, anchor: .bottom)
      .animation(
        animate
          ? .easeInOut(duration: duration).repeatForever(autoreverses: true).delay(delay)
          : .easeOut(duration: 0.2),
        value: animate
      )
  }
}
