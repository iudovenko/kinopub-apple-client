//
//  FocusedArt.swift
//  KinoPubAppleClient
//
//  The art behind a TV page: the focused title's. Cards report themselves through `\.focusedArt`; the page draws
//  `FocusedArtBackdrop`. An object of its own, so moving the focus redraws the backdrop, not the page.
//

import SwiftUI
import KinoPubUI
import KinoPubBackend

/// Waits for the focus to rest, so a quick run over the posters does not flash through all their colours.
@MainActor
@Observable
final class FocusedArt {
  private(set) var url: URL?
  @ObservationIgnored private var pending: Task<Void, Never>?

  func show(_ new: URL?) {
    pending?.cancel()
    guard let new, new != url else { return }
    guard url != nil else { url = new; return }
    pending = Task {
      try? await Task.sleep(for: .milliseconds(200))
      guard !Task.isCancelled else { return }
      url = new
    }
  }
}

struct FocusedArtBackdrop: View {
  let art: FocusedArt

  var body: some View {
    ArtBackdrop(url: art.url)
  }
}

extension View {
  /// Inside a card button's label: in focus the card gives the page its poster's colours.
  func showsArtInFocus(_ item: MediaItem) -> some View { modifier(ArtInFocus(url: URL(string: item.posters.medium))) }

  func showsArtInFocus(_ url: URL?) -> some View { modifier(ArtInFocus(url: url)) }
}

private struct ArtInFocus: ViewModifier {
  let url: URL?
  @Environment(\.focusedArt) private var focusedArt

  func body(content: Content) -> some View {
    content.onButtonFocus { focusedArt?.show(url) }
  }
}

extension EnvironmentValues {
  /// nil where the page behind the cards keeps its own background.
  @Entry var focusedArt: FocusedArt?
}
