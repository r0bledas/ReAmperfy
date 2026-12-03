//
//  SceneDelegate.swift
//  Amperfy
//
//  Created by Maximilian Bauer on 17.08.22.
//  Copyright (c) 2022 Maximilian Bauer. All rights reserved.
//
//  This program is free software: you can redistribute it and/or modify
//  it under the terms of the GNU General Public License as published by
//  the Free Software Foundation, either version 3 of the License, or
//  (at your option) any later version.
//

import AmperfyKit
import OSLog
import SwiftUI
import UIKit

// MARK: - MainSceneHostingViewController

@MainActor
protocol MainSceneHostingViewController: AnyObject {
  func navigateInLibrary(route: AppCoordinator.AppRoute)
  func displaySearch()
  func visualizePopupPlayer(
    direction: PopupPlayerDirection,
    animated: Bool,
    completion completionBlock: (() -> ())?
  )
}

// MARK: - SceneDelegate

class SceneDelegate: UIResponder, UIWindowSceneDelegate {
  public lazy var log = {
    AmperKit.shared.log
  }()

  var window: UIWindow?
  var coordinator: AppCoordinator?

  func scene(
    _ scene: UIScene,
    willConnectTo session: UISceneSession,
    options connectionOptions: UIScene.ConnectionOptions
  ) {
    os_log("willConnectTo", log: self.log, type: .info)

    if let shortcutItem = connectionOptions.shortcutItem,
       !appDelegate.quickActionsManager.applyModeShortCutItem(shortcutItem) {
      appDelegate.quickActionsManager.savedShortCutItemForLaterUse(savedShortCutItem: shortcutItem)
    }

    guard let windowScene = scene as? UIWindowScene else { return }
    window = UIWindow(windowScene: windowScene)
    appDelegate.window = window
    appDelegate.applyTextSize()

    #if targetEnvironment(macCatalyst)
      restoreMainWindowFrame(of: windowScene)
    #endif

    let isFirstMainWindow = !appDelegate.isInitialSyncResumeChecked
    appDelegate.isInitialSyncResumeChecked = true

    let initialPhase: AppCoordinator.RootPhase
    if let activeAccountInfo = AmperKit.shared.storage.settings.accounts.active {
      let account = appDelegate.storage.main.library.getAccount(info: activeAccountInfo)
      let isInitialSyncResumed = isFirstMainWindow
        && AmperKit.shared.storage.settings.user.isOnlineMode
        && !AmperKit.shared.libraryUpdater.isVisualUpadateNeeded
        && AmperKit.shared.storage.settings.accounts.getSetting(activeAccountInfo).read
        .isInitialSyncResumable
      if !AmperKit.shared.storage.settings.app.isLibrarySynced || isInitialSyncResumed {
        initialPhase = .sync(account)
      } else if AmperKit.shared.libraryUpdater.isVisualUpadateNeeded {
        initialPhase = .update
      } else {
        initialPhase = .main(account)
      }
    } else {
      initialPhase = .login
    }

    let coordinator = AppCoordinator(initialPhase: initialPhase)
    self.coordinator = coordinator
    let hostController = SwiftUIMainHostController(coordinator: coordinator)
    window?.rootViewController = hostController
    window?.makeKeyAndVisible()

    appDelegate.setAppAppearanceMode(style: appDelegate.storage.settings.user.appearanceMode)
    AmperfyAppShortcuts.updateAppShortcutParameters()
  }

  func showMain(account: Account) {
    coordinator?.transitionToMain(account: account)
  }

  func showSync(account: Account) {
    coordinator?.transitionToSync(account: account)
  }

  func showLogin() {
    coordinator?.transitionToLogin()
  }

  #if targetEnvironment(macCatalyst)
    private static let minimumWindowSize = CGSize(width: 400, height: 300)
    private static var lastClosedFrame: CGRect?

    private func restoreMainWindowFrame(of windowScene: UIWindowScene) {
      guard let frame = Self.lastClosedFrame,
            frame != windowScene.effectiveGeometry.systemFrame
      else { return }
      windowScene.requestGeometryUpdate(.Mac(systemFrame: frame)) { [weak self] error in
        os_log(
          "restore window frame failed: %s",
          log: self?.log ?? .default,
          type: .info,
          error.localizedDescription
        )
      }
    }

    private func rememberMainWindowFrame(of scene: UIScene) {
      guard let windowScene = scene as? UIWindowScene, !windowScene.isFullScreen else { return }
      let frame = windowScene.effectiveGeometry.systemFrame
      guard frame.width >= Self.minimumWindowSize.width,
            frame.height >= Self.minimumWindowSize.height
      else { return }
      Self.lastClosedFrame = frame
    }
  #endif

  func windowScene(
    _ windowScene: UIWindowScene,
    performActionFor shortcutItem: UIApplicationShortcutItem,
    completionHandler: @escaping (Bool) -> ()
  ) {
    os_log("windowScene shortcutItem", log: self.log, type: .info)
    guard appDelegate.isNormalInteraction else {
      return completionHandler(false)
    }
    let handled = appDelegate.quickActionsManager.handleShortCutItem(shortcutItem: shortcutItem)
    completionHandler(handled)
  }

  func sceneDidDisconnect(_ scene: UIScene) {
    os_log("sceneDidDisconnect", log: self.log, type: .info)
    #if targetEnvironment(macCatalyst)
      rememberMainWindowFrame(of: scene)
    #endif
    appDelegate.rebuildMainMenu()
  }

  func sceneDidBecomeActive(_ scene: UIScene) {
    os_log("sceneDidBecomeActive", log: self.log, type: .info)
    guard appDelegate.isNormalInteraction else {
      return
    }
    appDelegate.quickActionsManager.handleSavedShortCutItemIfSaved()
    appDelegate.rebuildMainMenu()
  }

  func sceneWillResignActive(_ scene: UIScene) {
    os_log("sceneWillResignActive", log: self.log, type: .info)
    guard appDelegate.isNormalInteraction else {
      return
    }
    appDelegate.quickActionsManager.configureQuickActions()
  }

  func sceneWillEnterForeground(_ scene: UIScene) {
    os_log("sceneWillEnterForeground", log: self.log, type: .info)
    AmperKit.shared.threadPerformanceMonitor.isInForeground = true
  }

  func sceneDidEnterBackground(_ scene: UIScene) {
    os_log("sceneDidEnterBackground", log: self.log, type: .info)
    AmperKit.shared.threadPerformanceMonitor.isInForeground = false
    guard appDelegate.isNormalInteraction else {
      return
    }
    appDelegate.scheduleAppRefresh()
  }

  func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
    os_log("openURLContexts", log: self.log, type: .info)
    guard appDelegate.isNormalInteraction else {
      return
    }
    for URLContext in URLContexts {
      _ = appDelegate.intentManager.handleIncoming(url: URLContext.url)
    }
  }
}
