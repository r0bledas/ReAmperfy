//
//  VisualizerPlayerView.swift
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

struct VisualizerPlayerView: View {
  @State
  private var visualizerType: VisualizerType = AmperKit.shared.storage.settings.user.selectedVisualizerType

  var body: some View {
    VStack(spacing: 12) {
      AudioVisualizerContent(visualizerType: visualizerType)
        .environmentObject(AmperKit.shared.player.audioAnalyzer)
        .frame(maxWidth: .infinity, maxHeight: .infinity)

      Picker("Visualizer Style", selection: $visualizerType) {
        ForEach(VisualizerType.allCases, id: \.self) { type in
          Label(type.displayName, systemImage: type.iconName).tag(type)
        }
      }
      .pickerStyle(.segmented)
      .padding(.horizontal)
      .onChange(of: visualizerType) { _, newValue in
        AmperKit.shared.storage.settings.user.selectedVisualizerType = newValue
      }
    }
    .onAppear {
      AmperKit.shared.player.audioAnalyzer.isActive = true
    }
    .onDisappear {
      AmperKit.shared.player.audioAnalyzer.isActive = false
    }
  }
}

private struct AudioVisualizerContent: View {
  @EnvironmentObject
  var audioAnalyzer: AudioAnalyzer
  let visualizerType: VisualizerType

  var body: some View {
    Group {
      switch visualizerType {
      case .waveform:
        WaveformView(magnitudes: audioAnalyzer.magnitudes, rms: audioAnalyzer.rms)
      case .spectrumBars:
        SpectrumBarsView(magnitudes: audioAnalyzer.magnitudes, barCount: 32)
      case .generativeArt:
        GenerativeArtView(magnitudes: audioAnalyzer.magnitudes, rms: audioAnalyzer.rms)
      case .ring:
        AmplitudeSpectrumView(
          shapeType: .ring,
          magnitudes: audioAnalyzer.magnitudes,
          range: 0 ..< 75,
          rms: audioAnalyzer.rms
        )
      }
    }
    .padding()
  }
}
