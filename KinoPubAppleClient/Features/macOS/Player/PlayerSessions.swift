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

@MainActor
@Observable
final class PlayerSessions {
  private var sessions: [UUID: PlayerPresentation] = [:]
  /// Bumped when a player window closes: main windows refresh their watch marks.
  private(set) var dismissals = 0

  /// «Страница сериала» asked from a player window: the main window opens it.
  var pendingShow: Int?

  var isEmpty: Bool { sessions.isEmpty }

  /// The same title already playing keeps its window (opening it again brings that window forward) instead of a
  /// second player playing over it.
  func register(_ presentation: PlayerPresentation) -> UUID {
    if let existing = sessions.first(where: { $0.value.item.id == presentation.item.id && $0.value.watchMode == presentation.watchMode }) {
      return existing.key
    }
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

