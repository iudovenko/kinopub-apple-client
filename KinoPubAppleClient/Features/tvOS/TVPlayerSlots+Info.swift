//
//  TVPlayerSlots+Info.swift
//  KinoPubAppleClient
//
//  Under the video of the Apple TV player (Down on the remote; docs/specs/tvos-1.3.md §15): the system info card with
//  the title's plot, facts and poster (PlayerManager+Info) and two buttons, «Следующая серия» and «С начала», and
//  beside it our «Серии» tab. The speed control, PiP, the sleep timer and «Серии» in the transport bar stay.
//

#if os(tvOS)
import AVKit
import SwiftUI
import KinoPubUI

extension TVPlayerSlots {
  func installInfo(on controller: AVPlayerViewController, manager: PlayerManager) {
    manager.loadInfo()
  }

  /// The card's buttons follow whether there is a next episode.
  func updateInfo(_ controller: AVPlayerViewController, manager: PlayerManager) {
    guard manager.watchMode == .media, infoOffersNext != manager.hasNextEpisode else { return }
    infoOffersNext = manager.hasNextEpisode
    controller.infoViewActions = infoActions(offersNext: manager.hasNextEpisode, manager: manager)
  }

  /// The buttons of the system's info card (it takes two at most).
  private func infoActions(offersNext: Bool, manager: PlayerManager) -> [UIAction] {
    var actions = [UIAction(title: String(localized: "Player_StartOver"),
                            image: Self.infoSymbol("arrow.counterclockwise")) { [weak manager] _ in
      manager?.startOver()
    }]
    if offersNext {
      actions.insert(UIAction(title: String(localized: "Player_NextEpisode"),
                              image: Self.infoSymbol("forward.end.fill")) { [weak manager] _ in
        manager?.skipToNextEpisode()
      }, at: 0)
    }
    return actions
  }

  /// The card stretches a symbol to the height of its button: drawn on a larger clear square it stays the size of the
  /// words beside it, and both symbols take the same room.
  private static func infoSymbol(_ name: String) -> UIImage? {
    let configuration = UIImage.SymbolConfiguration(pointSize: 24, weight: .semibold)
    guard let symbol = UIImage(systemName: name, withConfiguration: configuration) else { return nil }
    let side: CGFloat = 40
    return UIGraphicsImageRenderer(size: CGSize(width: side, height: side)).image { _ in
      symbol.draw(at: CGPoint(x: (side - symbol.size.width) / 2, y: (side - symbol.size.height) / 2))
    }.withRenderingMode(.alwaysTemplate)
  }
}
#endif
