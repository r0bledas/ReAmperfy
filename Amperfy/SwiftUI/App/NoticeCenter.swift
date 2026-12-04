//
//  NoticeCenter.swift
//  Amperfy
//
//  Created by ReAmperfy on 2026-12-03.
//
//  This program is free software: you can redistribute it and/or modify
//  it under the terms of the GNU General Public License as published by
//  the Free Software Foundation, either version 3 of the License, or
//  (at your option) any later version.
//

import Foundation
import Observation
import SwiftUI

// MARK: - Notice

struct Notice: Identifiable, Equatable {
  enum Style: Equatable {
    case info
    case success
    case warning
    case error

    var defaultSymbol: String {
      switch self {
      case .info: "info.circle.fill"
      case .success: "checkmark.circle.fill"
      case .warning: "exclamationmark.triangle.fill"
      case .error: "xmark.circle.fill"
      }
    }

    var tintColor: Color {
      switch self {
      case .info: .accentColor
      case .success: .green
      case .warning: .orange
      case .error: .red
      }
    }
  }

  let id = UUID()
  let title: String
  let subtitle: String?
  let systemImage: String
  let style: Style

  static func == (lhs: Notice, rhs: Notice) -> Bool {
    lhs.id == rhs.id
  }
}

// MARK: - NoticeCenter

/// Non-blocking, HIG-compliant feedback capsule manager for explicit user actions.
@MainActor
@Observable
final class NoticeCenter {
  static let shared = NoticeCenter()

  private(set) var currentNotice: Notice?
  private var dismissTask: Task<(), Never>?
  private var lastNoticeSignature: String?
  private var lastNoticeDate: Date?

  func show(
    title: String,
    subtitle: String? = nil,
    systemImage: String? = nil,
    style: Notice.Style = .info,
    duration: TimeInterval = 2.4
  ) {
    let signature = "\(title)|\(subtitle ?? "")"
    let now = Date()
    if signature == lastNoticeSignature,
       let lastDate = lastNoticeDate,
       now.timeIntervalSince(lastDate) < 2.0 {
      return
    }
    lastNoticeSignature = signature
    lastNoticeDate = now

    dismissTask?.cancel()
    let notice = Notice(
      title: title,
      subtitle: subtitle,
      systemImage: systemImage ?? style.defaultSymbol,
      style: style
    )
    withAnimation(.spring(response: 0.32, dampingFraction: 0.85)) {
      currentNotice = notice
    }

    let noticeId = notice.id
    dismissTask = Task { @MainActor [weak self] in
      try? await Task.sleep(for: .seconds(duration))
      guard !Task.isCancelled, let self, self.currentNotice?.id == noticeId else { return }
      self.dismiss()
    }
  }

  func dismiss() {
    dismissTask?.cancel()
    dismissTask = nil
    withAnimation(.easeOut(duration: 0.2)) {
      currentNotice = nil
    }
  }
}

// MARK: - NoticeBannerOverlay

struct NoticeBannerOverlay: View {
  @Environment(NoticeCenter.self)
  private var noticeCenter
  @State
  private var dragOffset: CGFloat = 0

  var body: some View {
    VStack {
      if let notice = noticeCenter.currentNotice {
        HStack(spacing: 10) {
          Image(systemName: notice.systemImage)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(notice.style.tintColor)

          VStack(alignment: .leading, spacing: 1) {
            Text(notice.title)
              .font(.subheadline.weight(.semibold))
              .foregroundStyle(.primary)
              .lineLimit(1)
            if let subtitle = notice.subtitle, !subtitle.isEmpty {
              Text(subtitle)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)
            }
          }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay(
          Capsule()
            .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5)
        )
        .shadow(color: .black.opacity(0.12), radius: 12, y: 4)
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .offset(y: min(dragOffset, 12))
        .opacity(dragOffset < 0 ? max(0.3, 1.0 + Double(dragOffset) / 80.0) : 1.0)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .transition(.move(edge: .top).combined(with: .opacity))
        .onTapGesture {
          dragOffset = 0
          noticeCenter.dismiss()
        }
        .highPriorityGesture(
          DragGesture(minimumDistance: 6)
            .onChanged { value in
              dragOffset = value.translation.height
            }
            .onEnded { value in
              if value.translation.height < -14 || value.predictedEndTranslation.height < -40 {
                dragOffset = 0
                noticeCenter.dismiss()
              } else {
                withAnimation(.spring(response: 0.25, dampingFraction: 0.8)) {
                  dragOffset = 0
                }
              }
            }
        )
        .onChange(of: notice.id) { _, _ in
          dragOffset = 0
        }
      }
      Spacer()
    }
    .allowsHitTesting(noticeCenter.currentNotice != nil)
    .animation(.spring(response: 0.32, dampingFraction: 0.85), value: noticeCenter.currentNotice)
  }
}
