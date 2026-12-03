//
//  ArtworkLoader.swift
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
import Foundation
import UIKit

@MainActor
final class ArtworkImageCache {
  static let shared = ArtworkImageCache()

  private let cache: NSCache<NSString, UIImage> = {
    let cache = NSCache<NSString, UIImage>()
    cache.countLimit = 400
    return cache
  }()

  private var inFlight: Set<String> = []

  func cachedImage(for path: String) -> UIImage? {
    cache.object(forKey: path as NSString)
  }

  func loadImage(at path: String) async -> UIImage? {
    if let cached = cache.object(forKey: path as NSString) {
      return cached
    }
    guard !inFlight.contains(path) else {
      try? await Task.sleep(for: .milliseconds(80))
      return cache.object(forKey: path as NSString)
    }
    inFlight.insert(path)
    defer { inFlight.remove(path) }

    let prepared: UIImage? = await Task.detached(priority: .userInitiated) {
      guard let image = UIImage(contentsOfFile: path) else { return nil }
      return await image.byPreparingForDisplay() ?? image
    }.value

    if let prepared {
      cache.setObject(prepared, forKey: path as NSString)
    }
    return prepared
  }

  func invalidate(path: String) {
    cache.removeObject(forKey: path as NSString)
  }

  func clear() {
    cache.removeAllObjects()
  }
}
