//
//  FocusedArt.swift
//  KinoPubUI
//
//  The art behind a TV's Home: the focused big card's (the hero's banner, a «Продолжить» card; docs/specs/tvos-1.3.md
//  §1). Those cards report themselves through `\.focusedArt`; the page draws `FocusedArtBackdrop`. An object of its
//  own, so moving the focus redraws the backdrop, not the page. Posters do not report: the owner found a backdrop
//  following every poster too much.
//

import SwiftUI

/// Waits for the focus to rest, so a quick run over the posters does not flash through all their colours.
@MainActor
@Observable
public final class FocusedArt {
  public private(set) var url: URL?
  @ObservationIgnored private var pending: Task<Void, Never>?
  @ObservationIgnored private let settle: Duration

  public init(settle: Duration = .milliseconds(200)) {
    self.settle = settle
  }

  /// The first art shows at once; another one once the focus has rested on it. nil keeps what is shown.
  public func show(_ new: URL?) {
    pending?.cancel()
    guard let new, new != url else { return }
    guard url != nil else { url = new; return }
    let settle = settle
    pending = Task { [weak self] in
      try? await Task.sleep(for: settle)
      guard !Task.isCancelled else { return }
      self?.url = new
    }
  }
}

/// The page's backdrop: the art of the title in focus. Draw it only where `focusedArt` is set.
public struct FocusedArtBackdrop: View {
  private let art: FocusedArt

  public init(art: FocusedArt) {
    self.art = art
  }

  public var body: some View {
    ArtBackdrop(url: art.url)
  }
}

public extension View {
  /// Inside a card button's label: in focus the card gives the page its art's colours.
  func showsArtInFocus(_ url: URL?) -> some View { modifier(ArtInFocus(url: url)) }

  /// A page with the focused title's art behind it (`ChromeMetrics.focusedBackdropMaxLuminance`): the cards below
  /// report to `art`, the backdrop shows it; elsewhere (or not `isEnabled`) the page keeps `fallback`.
  func focusedArtBackdrop(_ art: FocusedArt, fallback: Color = Color.KinoPub.background,
                          isEnabled: Bool = true) -> some View {
    modifier(FocusedArtPage(art: art, fallback: fallback, isEnabled: isEnabled))
  }
}

private struct ArtInFocus: ViewModifier {
  let url: URL?
  @Environment(\.focusedArt) private var focusedArt

  func body(content: Content) -> some View {
    content.onButtonFocus { focusedArt?.show(url) }
  }
}

private struct FocusedArtPage: ViewModifier {
  let art: FocusedArt
  let fallback: Color
  let isEnabled: Bool
  @Environment(\.chromeMetrics) private var metrics

  func body(content: Content) -> some View {
    let isOn = isEnabled && metrics.focusedBackdropMaxLuminance != nil
    content
      .environment(\.focusedArt, isOn ? art : nil)
      .background {
        // The fallback reaches under the safe areas as `.background(Color)` did before: on the Mac the sidebar's
        // glass and the title bar show the page's dark colour through them, not the window's lighter grey.
        if isOn { FocusedArtBackdrop(art: art) } else { fallback.ignoresSafeArea() }
      }
  }
}

public extension EnvironmentValues {
  /// nil where the page behind the cards keeps its own background.
  @Entry var focusedArt: FocusedArt?
}
