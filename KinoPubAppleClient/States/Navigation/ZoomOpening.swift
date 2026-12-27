//
//  ZoomOpening.swift
//  KinoPubAppleClient
//
//  A title opens out of its poster and folds back there. The card in focus (a TV) or under the finger says where from; a
//  title opened by a button (a banner's «О сериале») has no poster and appears as usual.
//

import SwiftUI
import KinoPubUI

/// What a card opens.
enum ZoomTarget: Hashable {
  case title(Int)
  case collection(Int)
}

/// The card in focus or just pressed. Not observed: it is only read when a page opens.
@MainActor
final class ZoomOrigin {
  private var source: UUID?
  private var target: ZoomTarget?
  /// A press opens its page at once: later the same title is opened by something else.
  private var expires: Date?

  func focused(_ source: UUID, target: ZoomTarget) {
    self.source = source
    self.target = target
    expires = nil
  }

  func pressed(_ source: UUID, target: ZoomTarget) {
    self.source = source
    self.target = target
    expires = .now.addingTimeInterval(1)
  }

  func source(for target: ZoomTarget) -> UUID? {
    guard self.target == target, expires.map({ $0 > .now }) ?? true else { return nil }
    return source
  }
}

extension EnvironmentValues {
  @Entry var zoomOrigin: ZoomOrigin?
  /// nil: titles open without the zoom.
  @Entry var zoomNamespace: Namespace.ID?
}

extension View {
  /// On the button of a card that opens `title`.
  func opensTitle(_ title: Int) -> some View { modifier(ZoomSource(target: .title(title))) }

  /// On the button of a card that opens `collection`.
  func opensCollection(_ collection: Int) -> some View { modifier(ZoomSource(target: .collection(collection))) }

  /// On the opened page.
  func opened(_ target: ZoomTarget, from origin: ZoomOrigin, in namespace: Namespace.ID?) -> some View {
    modifier(ZoomDestination(target: target, origin: origin, namespace: namespace))
  }
}

private struct ZoomSource: ViewModifier {
  let target: ZoomTarget
  @Environment(\.zoomOrigin) private var origin
  @Environment(\.zoomNamespace) private var namespace
  @State private var id = UUID()
  @FocusState private var isFocused: Bool

  func body(content: Content) -> some View {
    if let origin, let namespace {
      content
        .focused($isFocused)
        .onChange(of: isFocused) { _, now in if now { origin.focused(id, target: target) } }
        .environment(\.artworkZoomSource, ArtworkZoomSource(id: id, namespace: namespace,
                                                            willOpen: { origin.pressed(id, target: target) }))
    } else {
      content
    }
  }
}

private struct ZoomDestination: ViewModifier {
  @State private var source: UUID?
  private let namespace: Namespace.ID?

  init(target: ZoomTarget, origin: ZoomOrigin, namespace: Namespace.ID?) {
    _source = State(initialValue: origin.source(for: target))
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
