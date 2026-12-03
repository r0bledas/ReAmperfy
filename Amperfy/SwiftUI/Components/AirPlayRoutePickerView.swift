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

struct AirPlayRoutePickerView: UIViewRepresentable {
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
