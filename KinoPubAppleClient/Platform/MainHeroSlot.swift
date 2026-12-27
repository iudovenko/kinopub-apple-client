//
//  MainHeroSlot.swift
//  KinoPubAppleClient
//
//  The place for Home's hero (docs/specs/tvos.md §1.2). Only a TV has one; elsewhere the slot is empty, so Home's
//  body stays the same on every platform.
//

import SwiftUI

struct MainHeroSlot: View {
  let continueModel: ContinueWatchingModel
  /// The art the hero shows now, for the page's backdrop.
  @Binding var artURL: URL?

  var body: some View {
#if os(tvOS)
    MainHeroView(continueModel: continueModel, artURL: $artURL)
#else
    EmptyView()
#endif
  }
}
