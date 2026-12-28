//
//  MediaItemHeroSlot.swift
//  KinoPubAppleClient
//
//  The title page's full-screen header (docs/specs/tvos.md §1.4). Only a TV has one; elsewhere the page keeps its
//  card, and this slot is never shown (MediaItemView asks `metrics.showsTitleHero`).
//

import SwiftUI
import KinoPubBackend

struct MediaItemHeroSlot: View {
  let model: MediaItemModel
  let onPlayFromStart: (any PlayableItem) -> Void
  /// Some control of the header has got the focus.
  let onFocus: () -> Void

  var body: some View {
#if os(tvOS)
    MediaItemTVHeader(model: model, onPlayFromStart: onPlayFromStart, onFocus: onFocus)
#else
    EmptyView()
#endif
  }
}
