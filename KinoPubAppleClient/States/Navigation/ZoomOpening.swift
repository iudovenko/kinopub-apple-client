//
//  ZoomOpening.swift
//  KinoPubAppleClient
//
//  A TV opens a title out of its poster and folds it back there (docs/specs/tvos-1.3.md §14,
//  `ChromeMetrics.zoomsTitleOpen`). The card in focus says where from; a title opened by a button (a banner's
//  «О сериале») has no poster and appears as usual. With Reduce Motion every title appears as usual.
//

import SwiftUI
import KinoPubUI

/// The card in focus. Not observed: it is only read when a title opens.
@MainActor
final class ZoomOrigin {
  private var source: UUID?
  private var title: Int?

  func focused(_ source: UUID, title: Int) {
    self.source = source
    self.title = title
  }

  func source(for title: Int) -> UUID? { self.title == title ? source : nil }
}

extension EnvironmentValues {
  @Entry var zoomOrigin: ZoomOrigin?
  /// nil: titles open without the zoom.
  @Entry var zoomNamespace: Namespace.ID?
}

extension View {
  /// On the button of a card that opens `title`.
  func opensTitle(_ title: Int) -> some View { modifier(ZoomSource(title: title)) }

  /// On the opened title page.
  func opened(title: Int, from origin: ZoomOrigin, in namespace: Namespace.ID?) -> some View {
    modifier(ZoomDestination(title: title, origin: origin, namespace: namespace))
  }
}

private struct ZoomSource: ViewModifier {
  let title: Int
  @Environment(\.zoomOrigin) private var origin
  @Environment(\.zoomNamespace) private var namespace
  @State private var id = UUID()
  @FocusState private var isFocused: Bool

  func body(content: Content) -> some View {
    if let origin, let namespace {
      content
        .focused($isFocused)
        .onChange(of: isFocused) { _, now in if now { origin.focused(id, title: title) } }
        .environment(\.artworkZoomSource, ArtworkZoomSource(id: id, namespace: namespace))
    } else {
      content
    }
  }
}

private struct ZoomDestination: ViewModifier {
  @State private var source: UUID?
  private let namespace: Namespace.ID?

  init(title: Int, origin: ZoomOrigin, namespace: Namespace.ID?) {
    _source = State(initialValue: origin.source(for: title))
    self.namespace = namespace
  }

  func body(content: Content) -> some View {
    if let source, let namespace {
      content.zoomsOpen(from: source, in: namespace)
    } else {
      content
    }
  }
}
