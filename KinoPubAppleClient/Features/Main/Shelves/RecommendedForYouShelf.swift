//
//  RecommendedForYouShelf.swift
//  KinoPubAppleClient
//

import SwiftUI
import KinoPubUI
import KinoPubBackend

/// Main "You might like" shelf with an All / Movies / Series switch. The switch only narrows the personal
/// recommendations; it is independent of the catalog type chosen in the toolbar.
struct RecommendedForYouShelf: View {

  private var store = RecommendationsStore.shared
  @Environment(AuthState.self) private var authState: AuthState
  @AppStorage("mainRecoKind") private var kind: ContentKind = .all
  let content: VideoContentService

  private var isAuthorized: Bool { authState.userState == .authorized }
  private var items: [MediaItem] { store.items(kind: kind) }

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      Color.clear.frame(height: 0)
        .task(id: isAuthorized) {
          if isAuthorized { await store.load(content: content) } else { store.reset() }
        }
        .task(id: TopUpKey(kind: kind, ready: !store.shelves.isEmpty, hasProfile: store.hasTasteProfile)) {
          await store.topUp(kind: kind, content: content)
        }
      if store.showsPlaceholder {
        PosterShelf(title: "Reco_Main_Title", items: Array(MediaItem.skeletonMock().prefix(8)), isPlaceholder: true) {
          AppRoute.details($0)
        }
        .transition(.opacity)
      } else if !store.shelves.isEmpty {
        VStack(alignment: .leading, spacing: 10) {
          ShelfHeader(title: "Reco_Main_Title")
          Picker("Reco_Main_Title", selection: $kind) {
            Text("Reco_Kind_All").tag(ContentKind.all)
            Text("Reco_Kind_Movies").tag(ContentKind.movies)
            Text("Reco_Kind_Series").tag(ContentKind.series)
          }
          .pickerStyle(.segmented)
          .padding(.horizontal, 16)
          .accessibilityIdentifier("main.reco.kind")
          if items.isEmpty {
            Text("Reco_Nothing")
              .font(.subheadline)
              .foregroundStyle(Color.KinoPub.subtitle)
              .padding(.horizontal, 16)
              .padding(.vertical, 24)
              .accessibilityIdentifier("main.reco.empty")
          } else {
            PosterShelf(title: nil, items: items) { AppRoute.details($0) }
              .accessibilityIdentifier("main.reco.shelf")
          }
        }
        .transition(.opacity)
      }
    }
    .animation(.default, value: store.shelves)
    .animation(.default, value: store.showsPlaceholder)
    .onReceive(NotificationCenter.default.publisher(for: .networkRestored)) { _ in
      if isAuthorized { store.retryIfFailed(content: content) }
    }
  }

  private struct TopUpKey: Hashable {
    let kind: ContentKind
    let ready: Bool
    let hasProfile: Bool
  }
}
