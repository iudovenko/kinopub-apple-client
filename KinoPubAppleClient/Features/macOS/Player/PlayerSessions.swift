//
//  PlayerSessions.swift
//  KinoPubAppleClient
//
//  The Mac player opens in its own window (docs/specs/mac-architecture.md §3.4). A `PlayerPresentation` holds
//  `any PlayableItem`, which a `WindowGroup` cannot take as its value: the window gets a UUID and finds the
//  presentation here.
//

#if os(macOS)
import Foundation
import Observation

@Observable
final class PlayerSessions {
  private var sessions: [UUID: PlayerPresentation] = [:]
  /// Bumped when a player window closes: main windows refresh their watch marks.
  private(set) var dismissals = 0

  func register(_ presentation: PlayerPresentation) -> UUID {
    sessions[presentation.id] = presentation
    return presentation.id
  }

  func presentation(for id: UUID) -> PlayerPresentation? { sessions[id] }

  func remove(_ id: UUID) {
    guard sessions.removeValue(forKey: id) != nil else { return }
    dismissals += 1
  }
}
#endif

#if os(macOS)
import SwiftUI

extension EnvironmentValues {
  /// Closes the player on screen: the player window's own dismiss.
  @Entry var closePlayer: () -> Void = {}
}
#endif
