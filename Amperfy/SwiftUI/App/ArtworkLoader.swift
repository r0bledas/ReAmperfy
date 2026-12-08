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
import CoreGraphics
import Foundation
import ImageIO
import SwiftUI
import UIKit

// MARK: - ArtworkCacheTier

enum ArtworkCacheTier: String, Sendable {
  case thumbnail
  case detail

  var maxPixelSize: Int {
    switch self {
    case .thumbnail: 220
    case .detail: 768
    }
  }
}

// MARK: - ArtworkPalette

struct ArtworkPalette: Equatable, Sendable {
  let primary: Color
  let secondary: Color
  let highlight: Color
  let deep: Color

  static let fallback = ArtworkPalette(
    primary: Color(hue: 0.62, saturation: 0.55, brightness: 0.42),
    secondary: Color(hue: 0.72, saturation: 0.50, brightness: 0.28),
    highlight: Color(hue: 0.58, saturation: 0.60, brightness: 0.52),
    deep: Color(hue: 0.65, saturation: 0.45, brightness: 0.14)
  )
}

// MARK: - ArtworkImageCache

@MainActor
final class ArtworkImageCache {
  static let shared = ArtworkImageCache()

  private let cache: NSCache<NSString, UIImage> = {
    let cache = NSCache<NSString, UIImage>()
    cache.countLimit = 600
    cache.totalCostLimit = 64 * 1024 * 1024
    return cache
  }()

  private var paletteCache: [String: ArtworkPalette] = [:]
  private var inFlight: Set<String> = []

  private func cacheKey(for path: String, tier: ArtworkCacheTier) -> NSString {
    "\(tier.rawValue)|\(path)" as NSString
  }

  func cachedImage(for path: String, tier: ArtworkCacheTier = .thumbnail) -> UIImage? {
    if let exact = cache.object(forKey: cacheKey(for: path, tier: tier)) {
      return exact
    }
    // Fall back to detail image if already cached when thumbnail is requested (zero flash)
    if tier == .thumbnail,
       let detail = cache.object(forKey: cacheKey(for: path, tier: .detail)) {
      return detail
    }
    // Or temporarily show cached thumbnail while detail decodes (zero flash)
    if tier == .detail,
       let thumb = cache.object(forKey: cacheKey(for: path, tier: .thumbnail)) {
      return thumb
    }
    return nil
  }

  func cachedPalette(for path: String) -> ArtworkPalette? {
    paletteCache[path]
  }

  func loadImage(at path: String, tier: ArtworkCacheTier = .thumbnail) async -> UIImage? {
    let key = cacheKey(for: path, tier: tier)
    if let cached = cache.object(forKey: key) {
      return cached
    }
    let flightKey = key as String
    guard !inFlight.contains(flightKey) else {
      try? await Task.sleep(for: .milliseconds(50))
      return cache.object(forKey: key)
    }
    inFlight.insert(flightKey)
    defer { inFlight.remove(flightKey) }

    let maxPx = tier.maxPixelSize
    let prepared: UIImage? = await Task.detached(priority: .userInitiated) {
      Self.decodeDownsampledImage(at: path, maxPixelSize: maxPx)
    }.value

    if let prepared {
      let cost = Int(prepared.size.width * prepared.size.height * prepared.scale * prepared.scale * 4)
      cache.setObject(prepared, forKey: key, cost: cost)
    }
    return prepared
  }

  private nonisolated static func decodeDownsampledImage(at path: String, maxPixelSize: Int) -> UIImage? {
    let url = URL(fileURLWithPath: path)
    let sourceOptions: [CFString: Any] = [kCGImageSourceShouldCache: false]
    guard let source = CGImageSourceCreateWithURL(url as CFURL, sourceOptions as CFDictionary) else {
      return UIImage(contentsOfFile: path)
    }
    let downsampleOptions: [CFString: Any] = [
      kCGImageSourceCreateThumbnailFromImageAlways: true,
      kCGImageSourceShouldCacheImmediately: true,
      kCGImageSourceCreateThumbnailWithTransform: true,
      kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
    ]
    if let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, downsampleOptions as CFDictionary) {
      return UIImage(cgImage: cgImage)
    }
    return UIImage(contentsOfFile: path)
  }

  func palette(for path: String) async -> ArtworkPalette? {
    if let cached = paletteCache[path] {
      return cached
    }
    guard let image = await loadImage(at: path, tier: .thumbnail) else { return nil }
    let extracted = await Task.detached(priority: .userInitiated) {
      Self.extractVibrantPalette(from: image)
    }.value
    if paletteCache.count > 120 {
      paletteCache.removeAll()
    }
    paletteCache[path] = extracted
    return extracted
  }

  func invalidate(path: String) {
    cache.removeObject(forKey: cacheKey(for: path, tier: .thumbnail))
    cache.removeObject(forKey: cacheKey(for: path, tier: .detail))
    paletteCache.removeValue(forKey: path)
  }

  func clear() {
    cache.removeAllObjects()
    paletteCache.removeAll()
  }

  /// Extracts a lush, high-saturation ambient palette from artwork while rejecting
  /// near-black, near-white, and muddy desaturated pixels so red+black covers stay crimson.
  private nonisolated static func extractVibrantPalette(from image: UIImage) -> ArtworkPalette {
    guard let cgImage = image.cgImage else { return .fallback }
    let sampleSize = 32
    let bytesPerPixel = 4
    let bytesPerRow = sampleSize * bytesPerPixel
    var pixels = [UInt8](repeating: 0, count: sampleSize * sampleSize * bytesPerPixel)

    guard let context = CGContext(
      data: &pixels,
      width: sampleSize,
      height: sampleSize,
      bitsPerComponent: 8,
      bytesPerRow: bytesPerRow,
      space: CGColorSpaceCreateDeviceRGB(),
      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else {
      return .fallback
    }

    context.interpolationQuality = .low
    context.draw(cgImage, in: CGRect(x: 0, y: 0, width: sampleSize, height: sampleSize))

    struct HueBucket {
      var weight: Double = 0
      var hueSin: Double = 0
      var hueCos: Double = 0
      var satSum: Double = 0
      var briSum: Double = 0
    }

    let bucketCount = 12
    var buckets = [HueBucket](repeating: HueBucket(), count: bucketCount)
    var totalVibrantWeight = 0.0

    for i in stride(from: 0, to: pixels.count, by: 4) {
      let r = Double(pixels[i]) / 255.0
      let g = Double(pixels[i + 1]) / 255.0
      let b = Double(pixels[i + 2]) / 255.0
      let a = Double(pixels[i + 3]) / 255.0
      guard a > 0.5 else { continue }

      let maxC = max(r, g, b)
      let minC = min(r, g, b)
      let delta = maxC - minC
      let bri = maxC
      let sat = maxC > 0 ? delta / maxC : 0

      // Reject near-black, near-white, and muddy low-saturation pixels
      guard sat >= 0.22, bri >= 0.14, bri <= 0.97 else { continue }

      var hue: Double = 0
      if delta > 0 {
        if maxC == r {
          hue = ((g - b) / delta).truncatingRemainder(dividingBy: 6)
        } else if maxC == g {
          hue = ((b - r) / delta) + 2
        } else {
          hue = ((r - g) / delta) + 4
        }
        hue /= 6.0
        if hue < 0 { hue += 1.0 }
      }

      // Strongly favor vivid, saturated colors
      let brightnessWeight = 1.0 - abs(bri - 0.58) * 0.7
      let weight = sat * sat * max(brightnessWeight, 0.25)
      let idx = min(Int(hue * Double(bucketCount)), bucketCount - 1)
      let angle = hue * 2.0 * .pi
      buckets[idx].weight += weight
      buckets[idx].hueSin += sin(angle) * weight
      buckets[idx].hueCos += cos(angle) * weight
      buckets[idx].satSum += sat * weight
      buckets[idx].briSum += bri * weight
      totalVibrantWeight += weight
    }

    guard totalVibrantWeight > 0.5 else {
      // Monochrome / grayscale artwork: keep it rich dark slate rather than muddy brown
      return ArtworkPalette(
        primary: Color(hue: 0.60, saturation: 0.12, brightness: 0.34),
        secondary: Color(hue: 0.62, saturation: 0.10, brightness: 0.22),
        highlight: Color(hue: 0.58, saturation: 0.14, brightness: 0.44),
        deep: Color(hue: 0.60, saturation: 0.10, brightness: 0.10)
      )
    }

    let ranked = buckets.enumerated()
      .filter { $0.element.weight > 0 }
      .sorted { $0.element.weight > $1.element.weight }

    func hsb(from bucket: HueBucket) -> (h: Double, s: Double, b: Double) {
      var angle = atan2(bucket.hueSin, bucket.hueCos) / (2.0 * .pi)
      if angle < 0 { angle += 1.0 }
      let s = bucket.satSum / bucket.weight
      let b = bucket.briSum / bucket.weight
      return (angle, s, b)
    }

    let top = hsb(from: ranked[0].element)
    // Pick a secondary hue that is distinct if available, otherwise shift harmoniously
    let secondBucket = ranked.dropFirst().first { candidate in
      let dist = abs(candidate.offset - ranked[0].offset)
      let circularDist = min(dist, bucketCount - dist)
      return circularDist >= 2 && candidate.element.weight >= ranked[0].element.weight * 0.18
    }
    let second: (h: Double, s: Double, b: Double) = {
      if let secondBucket {
        return hsb(from: secondBucket.element)
      }
      let shiftedHue = (top.h + 0.06).truncatingRemainder(dividingBy: 1.0)
      return (shiftedHue, top.s, top.b)
    }()

    let primarySat = min(max(top.s * 1.25, 0.55), 0.96)
    let secondarySat = min(max(second.s * 1.20, 0.48), 0.92)
    let highlightHue = (top.h + 0.97).truncatingRemainder(dividingBy: 1.0)

    return ArtworkPalette(
      primary: Color(hue: top.h, saturation: primarySat, brightness: 0.62),
      secondary: Color(hue: second.h, saturation: secondarySat, brightness: 0.44),
      highlight: Color(hue: highlightHue, saturation: min(primarySat + 0.06, 1.0), brightness: 0.74),
      deep: Color(hue: top.h, saturation: min(primarySat * 0.85, 0.88), brightness: 0.18)
    )
  }
}
