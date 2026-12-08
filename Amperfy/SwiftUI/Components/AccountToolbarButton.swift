//
//  AccountToolbarButton.swift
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
import UIKit

// MARK: - AccountToolbarButton

struct AccountToolbarButton: View {
  @Environment(AppCoordinator.self)
  private var coordinator
  @Environment(AppThemeState.self)
  private var themeState

  var body: some View {
    Button {
      AppHaptics.tap()
      coordinator.isAccountSheetPresented = true
    } label: {
      if themeState.isOfflineMode {
        HStack(spacing: 4) {
          Image(systemName: "wifi.slash")
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.orange)
          Image(systemName: "person.crop.circle")
            .font(.title3)
        }
      } else {
        Image(systemName: "person.crop.circle")
          .font(.title3)
      }
    }
    .accessibilityLabel(themeState.isOfflineMode ? "Offline Mode — Account & Settings" : "Account & Settings")
  }
}

// MARK: - SyncLibraryToolbarButton

struct SyncLibraryToolbarButton: View {
  @Environment(AppThemeState.self)
  private var themeState

  private var resyncManager: LibraryResyncManager {
    LibraryResyncManager.shared
  }

  var body: some View {
    Button {
      AppHaptics.tap()
      resyncManager.startResync(for: AmperKit.shared.storage.settings.accounts.active)
    } label: {
      Image(systemName: "arrow.triangle.2.circlepath")
        .symbolEffect(.rotate, isActive: resyncManager.isSyncing)
    }
    .disabled(resyncManager.isSyncing || themeState.isOfflineMode)
    .accessibilityLabel(resyncManager.isSyncing ? "Syncing Library" : "Sync Library")
  }
}

// MARK: - AccountSwitcherSheet

struct AccountSwitcherSheet: View {
  private enum AccountRoute: Hashable {
    case listeningIntelligence
    case settings
  }

  @Environment(AppCoordinator.self)
  private var coordinator
  @Environment(AppThemeState.self)
  private var themeState
  @Environment(\.dismiss)
  private var dismiss

  @State
  private var path = NavigationPath()
  @State
  private var selectedDetent: PresentationDetent = .medium

  private var accounts: [AccountInfo] {
    AmperKit.shared.storage.settings.accounts.allAccounts
  }

  private var activeAccount: AccountInfo? {
    AmperKit.shared.storage.settings.accounts.active
  }

  var body: some View {
    NavigationStack(path: $path) {
      List {
        Section("Accounts") {
          ForEach(accounts, id: \.self) { accountInfo in
            let creds = AmperKit.shared.storage.settings.accounts.getSetting(accountInfo).read
              .loginCredentials
            let isActive = accountInfo == activeAccount
            Button {
              if !isActive {
                coordinator.switchAccount(accountInfo)
              } else {
                dismiss()
              }
            } label: {
              HStack(spacing: 12) {
                Circle()
                  .fill(
                    AmperKit.shared.storage.settings.accounts.getSetting(accountInfo).read
                      .themePreference.asSwiftUIColor
                  )
                  .frame(width: 12, height: 12)

                VStack(alignment: .leading, spacing: 2) {
                  Text(creds?.username ?? "Account")
                    .font(.body.weight(isActive ? .semibold : .regular))
                    .foregroundStyle(.primary)
                  Text(creds?.displayServerUrl ?? "")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                }

                Spacer()

                if isActive {
                  Image(systemName: "checkmark")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Color.accentColor)
                }
              }
            }
          }

          Button {
            dismiss()
            coordinator.isAddAccountPresented = true
          } label: {
            Label("Add Server Account", systemImage: "plus.circle")
          }
        }

        Section {
          Toggle(
            isOn: Binding(
              get: { themeState.isOfflineMode },
              set: { newValue in
                themeState.isOfflineMode = newValue
                (UIApplication.shared.delegate as? AppDelegate)?
                  .switchOnlineOfflineMode(isOfflineMode: newValue)
              }
            )
          ) {
            Label("Offline Mode", systemImage: "wifi.slash")
          }

          if !themeState.isOfflineMode,
             let appDel = UIApplication.shared.delegate as? AppDelegate,
             !appDel.networkMonitor.isConnectedToNetwork {
            Label("No network connection detected", systemImage: "exclamationmark.triangle.fill")
              .font(.caption)
              .foregroundStyle(.orange)
          }
        } footer: {
          Text("Limits playback and search to downloaded items.")
        }

        Section {
          Button {
            AppHaptics.tap()
            withAnimation(.spring(response: 0.35, dampingFraction: 0.86)) {
              selectedDetent = .large
            }
            path.append(AccountRoute.listeningIntelligence)
          } label: {
            HStack {
              Label("Listening Intelligence", systemImage: "waveform.path.ecg")
                .foregroundStyle(.primary)
              Spacer()
              let totalSeconds = ListeningIntelligenceStore.shared.snapshot().totalListenedSeconds
              if totalSeconds > 0 {
                Text(ListeningIntelligenceStore.formatListeningDuration(totalSeconds))
                  .font(.subheadline.monospacedDigit())
                  .foregroundStyle(.secondary)
              }
              Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.tertiary)
            }
          }

          #if targetEnvironment(macCatalyst)
            Button {
              dismiss()
              coordinator.isSettingsPresented = true
            } label: {
              Label("Settings", systemImage: "gear")
            }
          #else
            Button {
              AppHaptics.tap()
              withAnimation(.spring(response: 0.35, dampingFraction: 0.86)) {
                selectedDetent = .large
              }
              path.append(AccountRoute.settings)
            } label: {
              HStack {
                Label("Settings", systemImage: "gear")
                  .foregroundStyle(.primary)
                Spacer()
                Image(systemName: "chevron.right")
                  .font(.caption.weight(.semibold))
                  .foregroundStyle(.tertiary)
              }
            }
          #endif
        }
      }
      .navigationTitle("Account")
      .navigationBarTitleDisplayMode(.inline)
      .navigationDestination(for: AccountRoute.self) { route in
        switch route {
        case .listeningIntelligence:
          ListeningIntelligenceView()
        case .settings:
          SettingsView(onDismiss: { dismiss() }, embedInNavigationStack: false)
        }
      }
      .navigationDestination(for: NavigationTarget.self) { item in
        AnyView(item.view())
      }
      .toolbar {
        ToolbarItem(placement: .confirmationAction) {
          Button("Done") {
            dismiss()
          }
        }
      }
    }
    .presentationDetents([.medium, .large], selection: $selectedDetent)
    .onChange(of: path.count) { _, count in
      if count == 0 {
        withAnimation(.spring(response: 0.35, dampingFraction: 0.86)) {
          selectedDetent = .medium
        }
      }
    }
  }
}
