//
//  RootAppView.swift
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

struct RootAppView: View {
  @Bindable
  var coordinator: AppCoordinator

  var body: some View {
    ZStack {
      Group {
        switch coordinator.phase {
        case .login:
          LoginView(isModal: false)
        case let .sync(account):
          InitialSyncView(account: account)
            .id(account.managedObject.objectID)
        case .update:
          LibraryUpdateView()
        case let .main(account):
          MainShellView(account: account)
            .id(account.managedObject.objectID)
        }
      }

      NoticeBannerOverlay()
    }
    .tint(coordinator.themeState.accentColor)
    .environment(coordinator)
    .environment(coordinator.playerState)
    .environment(coordinator.noticeCenter)
    .environment(coordinator.themeState)
    .environmentObject(coordinator.settingsBridge.settings)
    .environment(\.managedObjectContext, appDelegate.storage.main.context)
  }
}
