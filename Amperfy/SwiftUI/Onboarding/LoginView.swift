//
//  LoginView.swift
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

struct LoginView: View {
  var isModal: Bool = false

  @Environment(AppCoordinator.self)
  private var coordinator
  @Environment(AppThemeState.self)
  private var themeState
  @Environment(\.dismiss)
  private var dismiss

  private enum Field: Hashable {
    case serverUrl
    case username
    case password
  }

  @FocusState
  private var focusedField: Field?
  @State
  private var serverUrl = ""
  @State
  private var username = ""
  @State
  private var password = ""
  @State
  private var isPasswordVisible = false
  @State
  private var selectedApiType: BackenApiType = .notDetected
  @State
  private var httpHeaders: [String: String] = [:]
  @State
  private var hasLoginCertificate = false
  @State
  private var isShowingAdvanced = false
  @State
  private var isLoggingIn = false
  @State
  private var errorMessage: String?

  private var advancedSummary: String {
    switch (!httpHeaders.isEmpty, hasLoginCertificate) {
    case (false, false): return "None"
    case (true, false): return "Headers"
    case (false, true): return "Certificate"
    case (true, true): return "Headers + Certificate"
    }
  }

  var body: some View {
    NavigationStack {
      Form {
        Section {
          VStack(spacing: 10) {
            Image(uiImage: .appIconTemplate)
              .resizable()
              .scaledToFit()
              .frame(width: 64, height: 64)
              .foregroundStyle(themeState.accentColor)

            Text("ReAmperfy")
              .font(.largeTitle.bold())

            Text("Connect to your Navidrome, Subsonic, or Ampache server.")
              .font(.subheadline)
              .foregroundStyle(.secondary)
              .multilineTextAlignment(.center)
          }
          .frame(maxWidth: .infinity)
          .padding(.vertical, 12)
          .listRowBackground(Color.clear)
        }

        if let errorMessage {
          Section {
            HStack(alignment: .top, spacing: 10) {
              Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.red)
              Text(errorMessage)
                .font(.subheadline)
                .foregroundStyle(.red)
            }
          }
        }

        Section("Server") {
          TextField("https://music.example.com", text: $serverUrl)
            .textContentType(.URL)
            .keyboardType(.URL)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .submitLabel(.next)
            .focused($focusedField, equals: .serverUrl)
            .onSubmit { focusedField = .username }

          Picker("API", selection: $selectedApiType) {
            Text(BackenApiType.notDetected.selectorDescription).tag(BackenApiType.notDetected)
            Text(BackenApiType.subsonic.selectorDescription).tag(BackenApiType.subsonic)
            Text(BackenApiType.subsonic_legacy.selectorDescription).tag(BackenApiType.subsonic_legacy)
            Text(BackenApiType.ampache.selectorDescription).tag(BackenApiType.ampache)
          }
        }

        Section("Credentials") {
          TextField("Username", text: $username)
            .textContentType(.username)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .submitLabel(.next)
            .focused($focusedField, equals: .username)
            .onSubmit { focusedField = .password }

          HStack {
            if isPasswordVisible {
              TextField("Password", text: $password)
                .textContentType(.password)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.go)
                .focused($focusedField, equals: .password)
                .onSubmit {
                  if !isLoggingIn { Task { await performLogin() } }
                }
            } else {
              SecureField("Password", text: $password)
                .textContentType(.password)
                .submitLabel(.go)
                .focused($focusedField, equals: .password)
                .onSubmit {
                  if !isLoggingIn { Task { await performLogin() } }
                }
            }
            Button {
              isPasswordVisible.toggle()
            } label: {
              Image(systemName: isPasswordVisible ? "eye.slash" : "eye")
                .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isPasswordVisible ? "Hide Password" : "Show Password")
          }
        }

        Section {
          Button {
            isShowingAdvanced = true
          } label: {
            HStack {
              Text("Advanced Network Options")
                .foregroundStyle(.primary)
              Spacer()
              Text(advancedSummary)
                .foregroundStyle(.secondary)
              Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.tertiary)
            }
          }
        }

        Section {
          Button {
            Task { await performLogin() }
          } label: {
            HStack {
              Spacer()
              if isLoggingIn {
                ProgressView()
                  .padding(.trailing, 6)
              }
              Text(isLoggingIn ? "Signing In…" : "Sign In")
                .font(.headline)
              Spacer()
            }
            .padding(.vertical, 4)
          }
          .disabled(isLoggingIn)
        }
      }
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        if isModal {
          ToolbarItem(placement: .cancellationAction) {
            Button("Cancel") {
              dismiss()
            }
          }
        }
      }
      .sheet(isPresented: $isShowingAdvanced, onDismiss: {
        hasLoginCertificate = ClientCertificateManager.shared.hasCertificate(
          tag: ClientCertificateManager.loginTag
        )
      }) {
        AdvancedLoginOptionsView(
          headers: httpHeaders,
          onHeadersChange: { httpHeaders = $0 },
          onDismiss: {},
          onDone: { isShowingAdvanced = false }
        )
      }
      .onAppear {
        hasLoginCertificate = ClientCertificateManager.shared.hasCertificate(
          tag: ClientCertificateManager.loginTag
        )
        if !isModal,
           let credentials = appDelegate.storage.settings.accounts.getSetting(nil).read
           .loginCredentials {
          if serverUrl.isEmpty {
            serverUrl = credentials.serverUrl
          }
          if username.isEmpty {
            username = credentials.username
          }
          if httpHeaders.isEmpty {
            httpHeaders = credentials.httpHeaders
          }
        }
        LocalNetworkAuthorization.shared.trigger()
      }
      .onDisappear {
        LocalNetworkAuthorization.shared.stop()
      }
    }
  }

  @MainActor
  private func performLogin() async {
    withAnimation { errorMessage = nil }

    let trimmedUrl = serverUrl.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmedUrl.isEmpty else {
      errorMessage = "Please enter your server URL."
      return
    }
    guard trimmedUrl.hasPrefix("https://") || trimmedUrl.hasPrefix("http://") else {
      errorMessage = "Server URL must begin with 'https://' or 'http://'."
      return
    }
    guard !username.isEmpty else {
      errorMessage = "Please enter your username."
      return
    }
    guard !password.isEmpty else {
      errorMessage = "Please enter your password."
      return
    }

    var credentials = LoginCredentials(serverUrl: trimmedUrl, username: username, password: password)
    credentials.httpHeaders = httpHeaders
    var accountInfo = Account.createInfo(credentials: credentials)

    guard !appDelegate.storage.settings.accounts.allAccounts.contains(where: { $0 == accountInfo })
    else {
      errorMessage = "This account has already been added."
      return
    }

    isLoggingIn = true
    defer { isLoggingIn = false }

    do {
      let meta = appDelegate.getMeta(accountInfo)
      let authenticatedApiType = try await meta.backendApi.login(
        apiType: selectedApiType,
        credentials: credentials
      )
      credentials.backendApi = authenticatedApiType
      accountInfo = Account.createInfo(credentials: credentials)
      meta.backendApi.selectedApi = authenticatedApiType
      meta.account.assignInfo(info: accountInfo)
      appDelegate.storage.main.saveContext()
      appDelegate.storage.settings.accounts.login(credentials)
      appDelegate.storage.settings.accounts.updateSetting(accountInfo) { accountSettings in
        accountSettings.isAutoDownloadLatestSongsActive = true
      }
      meta.backendApi.provideCredentials(credentials: credentials)

      try? ClientCertificateManager.shared.moveCertificate(
        from: ClientCertificateManager.loginTag,
        to: ClientCertificateManager.accountTag(for: accountInfo.ident)
      )

      appDelegate.notificationHandler.post(name: .accountAdded, object: nil, userInfo: nil)
      appDelegate.notificationHandler.post(name: .accountActiveChanged, object: nil, userInfo: nil)
      AmperfyAppShortcuts.updateAppShortcutParameters()

      if isModal {
        dismiss()
      }
      coordinator.transitionToSync(account: meta.account)
    } catch {
      if error is AuthenticationError {
        errorMessage = error.localizedDescription
      } else if LocalNetworkAuthorization.shared.isDenied {
        errorMessage =
          "Local network access is denied. Allow access in Settings > Privacy & Security > Local Network."
      } else {
        errorMessage = "Could not sign in: \(error.localizedDescription)"
      }
      appDelegate.resetMeta(accountInfo)
    }
  }
}
