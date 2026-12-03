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
          .foregroundStyle(.red)
          .padding(.horizontal, 10)
          .padding(.vertical, 4)
          .background(.red.opacity(0.15), in: Capsule())
        Spacer()
      }
      .padding(.vertical, 6)
    } else {
      VStack(spacing: 6) {
        GeometryReader { geo in
          let width = max(geo.size.width, 1)
          let fraction = duration > 0 ? min(max(displayedElapsed / duration, 0), 1) : 0
          ZStack(alignment: .leading) {
            Capsule()
              .fill(Color.primary.opacity(0.18))
              .frame(height: isDragging ? 7 : 4)

            Capsule()
              .fill(Color.primary)
              .frame(width: width * fraction, height: isDragging ? 7 : 4)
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
          .animation(.easeOut(duration: 0.12), value: isDragging)
        }
        .frame(height: 22)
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

        HStack {
          Text(Int(displayedElapsed).asColonDurationString)
            .font(.caption.monospacedDigit())
            .foregroundStyle(.secondary)
          Spacer()
          Text("-" + Int(displayedRemaining).asColonDurationString)
            .font(.caption.monospacedDigit())
            .foregroundStyle(.secondary)
        }
      }
    }
  }
}
