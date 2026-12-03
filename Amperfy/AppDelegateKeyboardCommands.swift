//
//  AppDelegateKeyboardCommands.swift
//  Amperfy
//
//  Created by Maximilian Bauer on 24.02.24.
//  Copyright (c) 2024 Maximilian Bauer. All rights reserved.
//
//  This program is free software: you can redistribute it and/or modify
//  it under the terms of the GNU General Public License as published by
//  the Free Software Foundation, either version 3 of the License, or
//  (at your option) any later version.
//

import OSLog
import UIKit

// MARK: - KeyboardCommand

struct KeyboardCommand: Equatable {
  let input: String
  let modifierFlags: UIKeyModifierFlags
}

// MARK: - KeyboardCommands

@MainActor
enum KeyboardCommands: CaseIterable {
  case togglePausePlay
  case previous
  case next
  case search
  case repeatPlayback
  case shuffle
  case musicPodcastMode
  case openClosePlayer

  var name: String {
    switch self {
    case .togglePausePlay: "Toggle Play and Pause"
    case .previous: "Play Previous"
    case .next: "Play Next"
    case .search: "Search"
    case .repeatPlayback: "Repeat"
    case .shuffle: "Shuffle"
    case .musicPodcastMode: "Switch between Music and Podcast mode"
    case .openClosePlayer: "Open/Close Player"
    }
  }

  var asCommand: KeyboardCommand {
    switch self {
    case .togglePausePlay: KeyboardCommand(input: " ", modifierFlags: [])
    case .previous: KeyboardCommand(input: UIKeyCommand.inputLeftArrow, modifierFlags: [])
    case .next: KeyboardCommand(input: UIKeyCommand.inputRightArrow, modifierFlags: [])
    case .search: KeyboardCommand(input: "f", modifierFlags: [.command])
    case .repeatPlayback: KeyboardCommand(input: "r", modifierFlags: [])
    case .shuffle: KeyboardCommand(input: "s", modifierFlags: [])
    case .musicPodcastMode: KeyboardCommand(input: "m", modifierFlags: [])
    case .openClosePlayer: KeyboardCommand(input: "p", modifierFlags: [])
    }
  }

  static func isA(cmd: KeyboardCommand) -> KeyboardCommands? {
    Self.allCases.first { $0.asCommand == cmd }
  }

  func asUIKeyCommand(action: Selector) -> UIKeyCommand {
    let keyCmd = asCommand
    let cmd = UIKeyCommand(input: keyCmd.input, modifierFlags: keyCmd.modifierFlags, action: action)
    cmd.title = name
    return cmd
  }
}

extension AppDelegate {
  open override var canBecomeFirstResponder: Bool {
    true
  }

  open override var keyCommands: [UIKeyCommand]? {
    KeyboardCommands.allCases.map { cmd in
      cmd.asUIKeyCommand(action: #selector(handleKeyCommand(sender:)))
    }
  }

  @objc
  fileprivate func handleKeyCommand(sender: UIKeyCommand) {
    guard let senderInput = sender.input,
          storage.settings.app.isLibrarySynced
    else { return }
    let cmd = KeyboardCommand(input: senderInput, modifierFlags: sender.modifierFlags)
    guard let cmdEnum = KeyboardCommands.isA(cmd: cmd) else { return }

    os_log("KeyboardCommand: %s", log: self.log, type: .info, cmdEnum.name)

    switch cmdEnum {
    case .togglePausePlay:
      player.togglePlayPause()
    case .previous:
      player.playPreviousOrReplay()
    case .next:
      player.playNext()
    case .search:
      displaySearchTab()
    case .repeatPlayback:
      player.setRepeatMode(player.repeatMode.nextMode)
    case .shuffle:
      player.toggleShuffle()
    case .musicPodcastMode:
      player.setPlayerMode(player.playerMode.nextMode)
    case .openClosePlayer:
      visualizePopupPlayer(direction: .toggle, animated: true)
    }
  }
}
