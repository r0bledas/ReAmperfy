//
//  AirPlayRoutePickerView.swift
//  Amperfy
//
//  Created by ReAmperfy on 2026-12-03.
//
//  This program is free software: you can redistribute it and/or modify
//  it under the terms of the GNU General Public License as published by
//  the Free Software Foundation, either version 3 of the License, or
//  (at your option) any later version.
//

import AVKit
import SwiftUI
import UIKit

/// Lightweight wrapper that defers `AVRoutePickerView` instantiation until after
/// the Now Playing zoom transition settles, preventing CoreAudio IPC stalls and audio chops.
struct AirPlayRoutePickerView: View {
  var tintColor: UIColor = .secondaryLabel
  @State
  private var isPickerMounted = false

  var body: some View {
    ZStack {
      if isPickerMounted {
        RawAirPlayRoutePickerView(tintColor: tintColor)
      } else {
        Image(systemName: "airplayaudio")
          .font(.system(size: 20, weight: .medium))
          .foregroundStyle(.secondary)
      }
    }
    .task {
      guard !isPickerMounted else { return }
      try? await Task.sleep(for: .milliseconds(320))
      guard !Task.isCancelled else { return }
      isPickerMounted = true
    }
  }
}

private struct RawAirPlayRoutePickerView: UIViewRepresentable {
  var tintColor: UIColor = .secondaryLabel
  @Environment(AppThemeState.self)
  private var themeState

  func makeUIView(context: Context) -> AVRoutePickerView {
    let picker = AVRoutePickerView()
    picker.tintColor = tintColor
    picker.activeTintColor = UIColor(themeState.accentColor)
    picker.prioritizesVideoDevices = false
    return picker
  }

  func updateUIView(_ uiView: AVRoutePickerView, context: Context) {
    uiView.tintColor = tintColor
    uiView.activeTintColor = UIColor(themeState.accentColor)
  }
}
