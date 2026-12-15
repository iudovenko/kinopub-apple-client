//
//  MainShelvesHeader.swift
//  KinoPubAppleClient
//

import SwiftUI
import KinoPubBackend

/// The shelves above the catalog on Main. Each shelf is its own view; this only lists them.
struct MainShelvesHeader: View {
  @State private var continueModel = ContinueWatchingModel()
  @AppStorage(AppFeatureFlags.showNewEpisodesKey) private var showNewEpisodes = true
  let content: VideoContentService
  let actions: UserActionsService
  let reloadToken: Int
  let onContinue: (ContinueItem) async -> Void
  var onChooseEpisode: (ContinueItem) -> Void = { _ in }

  var body: some View {
    ContinueWatchingView(model: continueModel, content: content, actions: actions, reloadToken: reloadToken, onOpen: onContinue,
                         onChooseEpisode: onChooseEpisode)
    if showNewEpisodes {
      NewEpisodesShelf(content: content, actions: actions, reloadToken: reloadToken,
                       hiddenIds: Set(continueModel.items.map(\.id)))
    }
    // "You might like": one shelf from the shared session cache, with the All / Movies / Series switch.
    RecommendedForYouShelf(content: content)
    // Rarely useful, so it sits last, right above the catalog.
    TonightCard(content: content)
  }
}
