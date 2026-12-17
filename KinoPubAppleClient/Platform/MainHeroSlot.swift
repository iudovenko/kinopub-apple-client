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

  var body: some View {
#if os(tvOS)
    MainHeroView(continueModel: continueModel)
#else
    EmptyView()
#endif
  }
}
