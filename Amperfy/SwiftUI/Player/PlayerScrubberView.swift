//
//  PlayerScrubberView.swift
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

struct PlayerScrubberView: View {
  var qualityText: String?
  var onQualityTap: (() -> ())?

  @Environment(PlayerState.self)
  private var playerState
  @State
  private var isDragging = false
  @State
  private var dragTime: Double = 0

  private var duration: Double {
    max(playerState.duration, 0)
  }

  private var displayedElapsed: Double {
    isDragging ? dragTime : min(max(playerState.elapsedTime, 0), max(duration, 0.001))
  }

  private var displayedRemaining: Double {
    max(duration - displayedElapsed, 0)
  }

  var body: some View {
    if playerState.isLiveRadio {
      HStack {
        Spacer()
        Label("LIVE", systemImage: "dot.radiowaves.left.and.right")
          .font(.caption.weight(.bold))
          .foregroundStyle(.white)
          .padding(.horizontal, 12)
          .padding(.vertical, 5)
          .background(.red.opacity(0.85), in: Capsule())
        Spacer()
      }
      .padding(.vertical, 8)
    } else {
      VStack(spacing: 4) {
        GeometryReader { geo in
          let width = max(geo.size.width, 1)
          let fraction = duration > 0 ? min(max(displayedElapsed / duration, 0), 1) : 0
          ZStack(alignment: .leading) {
            Capsule()
              .fill(Color.primary.opacity(0.22))
              .frame(height: isDragging ? 10 : 6)

            Capsule()
              .fill(Color.primary.opacity(isDragging ? 1.0 : 0.88))
              .frame(width: max(width * fraction, isDragging ? 10 : 6), height: isDragging ? 10 : 6)
          }
          .frame(maxHeight: .infinity)
          .contentShape(Rectangle())
          .gesture(
            DragGesture(minimumDistance: 0)
              .onChanged { value in
                guard duration > 0 else { return }
                isDragging = true
                let ratio = min(max(value.location.x / width, 0), 1)
                dragTime = ratio * duration
              }
              .onEnded { value in
                guard duration > 0 else {
                  isDragging = false
                  return
                }
                let ratio = min(max(value.location.x / width, 0), 1)
                let target = ratio * duration
                isDragging = false
                playerState.seek(to: target)
              }
          )
          .animation(.easeOut(duration: 0.14), value: isDragging)
        }
        .frame(height: 32)
        .accessibilityElement()
        .accessibilityLabel("Playback Position")
        .accessibilityValue("\(Int(displayedElapsed).asColonDurationString) of \(Int(duration).asColonDurationString)")
        .accessibilityAdjustableAction { direction in
          guard duration > 0 else { return }
          switch direction {
          case .increment:
            playerState.seek(to: min(displayedElapsed + 15, duration))
          case .decrement:
            playerState.seek(to: max(displayedElapsed - 15, 0))
          @unknown default:
            break
          }
        }

        ZStack {
          HStack(alignment: .center) {
            Text(Int(displayedElapsed).asColonDurationString)
              .font(.caption.weight(.medium).monospacedDigit())
              .foregroundStyle(.secondary)

            Spacer(minLength: 8)

            Text("-" + Int(displayedRemaining).asColonDurationString)
              .font(.caption.weight(.medium).monospacedDigit())
              .foregroundStyle(.secondary)
          }

          if let qualityText, let onQualityTap {
            Button(action: onQualityTap) {
              Text(qualityText)
                .font(.caption2.weight(.semibold).monospacedDigit())
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .padding(.horizontal, 9)
                .padding(.vertical, 3)
                .background(Color.primary.opacity(0.12), in: Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Audio quality: \(qualityText). Show info.")
          }
        }
      }
    }
  }
}

// MARK: - PlayerVolumeBar

/// Lightweight, crash-free drag-gesture volume bar for Mac Catalyst (avoids SwiftUI Slider quirks).
struct PlayerVolumeBar: View {
  var compact: Bool = false

  @Environment(PlayerState.self)
  private var playerState
  @State
  private var isDragging = false
  @State
  private var previousNonZeroVolume: Float = 0.7

  private var speakerIcon: String {
    if playerState.volume <= 0.01 {
      return "speaker.slash.fill"
    } else if playerState.volume < 0.35 {
      return "speaker.wave.1.fill"
    } else if playerState.volume < 0.7 {
      return "speaker.wave.2.fill"
    }
    return "speaker.wave.3.fill"
  }

  var body: some View {
    HStack(spacing: compact ? 6 : 10) {
      Button {
        if playerState.volume > 0.01 {
          previousNonZeroVolume = playerState.volume
          playerState.setVolume(0)
        } else {
          playerState.setVolume(max(previousNonZeroVolume, 0.3))
        }
      } label: {
        Image(systemName: speakerIcon)
          .font(.system(size: compact ? 13 : 14, weight: .medium))
          .foregroundStyle(.secondary)
          .frame(width: 22, height: 22)
          .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .accessibilityLabel(playerState.volume <= 0.01 ? "Unmute" : "Mute")

      GeometryReader { geo in
        let width = max(geo.size.width, 1)
        let fraction = CGFloat(min(max(playerState.volume, 0), 1))
        let trackHeight: CGFloat = isDragging ? 7 : 4
        ZStack(alignment: .leading) {
          Capsule()
            .fill(Color.primary.opacity(0.20))
            .frame(height: trackHeight)

          Capsule()
            .fill(Color.primary.opacity(isDragging ? 1.0 : 0.85))
            .frame(width: max(width * fraction, trackHeight), height: trackHeight)
        }
        .frame(maxHeight: .infinity)
        .contentShape(Rectangle())
        .gesture(
          DragGesture(minimumDistance: 0)
            .onChanged { value in
              isDragging = true
              let ratio = Float(min(max(value.location.x / width, 0), 1))
              playerState.setVolume(ratio)
            }
            .onEnded { value in
              let ratio = Float(min(max(value.location.x / width, 0), 1))
              playerState.setVolume(ratio)
              isDragging = false
            }
        )
        .animation(.easeOut(duration: 0.12), value: isDragging)
      }
      .frame(width: compact ? 84 : nil, height: 24)
      .accessibilityElement()
      .accessibilityLabel("Volume")
      .accessibilityValue("\(Int(playerState.volume * 100)) percent")

      if !compact {
        Image(systemName: "speaker.wave.3.fill")
          .font(.system(size: 14, weight: .medium))
          .foregroundStyle(.secondary)
      }
    }
  }
}
