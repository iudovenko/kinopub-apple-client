//
//  MainShelvesHeader.swift
//  KinoPubAppleClient
//

import SwiftUI
import KinoPubBackend

/// The shelves above the catalog on Main. Each shelf is its own view; this only lists them.
struct MainShelvesHeader: View {
  @StateObject private var continueModel = ContinueWatchingModel()
  let content: VideoContentService
  let actions: UserActionsService
  let reloadToken: Int
  let onContinue: (ContinueItem) -> Void

  var body: some View {
    ContinueWatchingView(model: continueModel, content: content, actions: actions, reloadToken: reloadToken, onOpen: onContinue)
    TonightCard(content: content)
    NewEpisodesShelf(content: content, actions: actions, reloadToken: reloadToken,
                     hiddenIds: Set(continueModel.items.map(\.id)))
    // "You might like": one shelf from the shared session cache, with the All / Movies / Series switch.
    RecommendedForYouShelf(content: content)
  }
}
