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

/// Zero-IPC AirPlay trigger button. Never allocates `AVRoutePickerView` (and therefore
/// never triggers CoreAudio route-discovery IPC on the main thread) until the user taps it.
struct AirPlayRoutePickerView: View {
  var tintColor: UIColor = .secondaryLabel
  @State
  private var triggerToken = 0
  @State
  private var hasRequestedPicker = false

  var body: some View {
    Button {
      AppHaptics.tap()
      hasRequestedPicker = true
      triggerToken &+= 1
    } label: {
      Image(systemName: "airplayaudio")
        .font(.system(size: 20, weight: .medium))
        .foregroundStyle(Color(uiColor: tintColor))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .accessibilityLabel("AirPlay & Audio Output")
    .background {
      if hasRequestedPicker {
        OnDemandAVRoutePickerTrigger(triggerToken: triggerToken)
          .frame(width: 1, height: 1)
          .opacity(0.01)
          .allowsHitTesting(false)
      }
    }
  }
}

private struct OnDemandAVRoutePickerTrigger: UIViewRepresentable {
  let triggerToken: Int

  final class Coordinator {
    var lastTriggeredToken = 0
  }

  func makeCoordinator() -> Coordinator {
    Coordinator()
  }

  func makeUIView(context: Context) -> AVRoutePickerView {
    let picker = AVRoutePickerView(frame: CGRect(x: 0, y: 0, width: 1, height: 1))
    picker.prioritizesVideoDevices = false
    picker.isHidden = true
    return picker
  }

  func updateUIView(_ uiView: AVRoutePickerView, context: Context) {
    guard context.coordinator.lastTriggeredToken != triggerToken else { return }
    context.coordinator.lastTriggeredToken = triggerToken
    DispatchQueue.main.async {
      for subview in uiView.subviews {
        if let button = subview as? UIButton {
          button.sendActions(for: .touchUpInside)
          break
        }
      }
    }
  }
}
