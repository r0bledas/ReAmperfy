//
//  LocalNetworkAuthorization.swift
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
import Network

/// Triggers the local network permission prompt by browsing for a Bonjour service.
/// iOS only asks on the first local network access, which would otherwise be the login request itself.
@MainActor
final class LocalNetworkAuthorization {
  static let shared = LocalNetworkAuthorization()
  private static let serviceType = "_amperfy-lnp._tcp"

  private(set) var isDenied = false
  private var browser: NWBrowser?

  func trigger() {
    guard browser == nil else { return }
    isDenied = false
    let browser = NWBrowser(
      for: .bonjour(type: Self.serviceType, domain: nil),
      using: NWParameters()
    )
    browser.stateUpdateHandler = { [weak self] state in
      MainActor.assumeIsolated {
        guard let self else { return }
        switch state {
        case let .waiting(error):
          self.isDenied = Self.isPolicyDenied(error)
        case .ready:
          self.isDenied = false
        case let .failed(error):
          self.isDenied = Self.isPolicyDenied(error)
          self.stop()
        default:
          break
        }
      }
    }
    browser.start(queue: .main)
    self.browser = browser
  }

  func stop() {
    browser?.cancel()
    browser = nil
  }

  private static func isPolicyDenied(_ error: NWError) -> Bool {
    error == .dns(DNSServiceErrorType(kDNSServiceErr_PolicyDenied))
  }
}
