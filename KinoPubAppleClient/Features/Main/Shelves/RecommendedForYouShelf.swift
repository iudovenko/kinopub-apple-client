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
  @Environment(\.screenInset) private var screenInset
  @Environment(\.horizontalSizeClass) private var sizeClass
  @Environment(\.chromeMetrics) private var metrics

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
        .overlay { RecoSourceMarker(source: store.firstShelvesSource) }
      if store.showsPlaceholder {
        // The real header (with the kind capsules, disabled), so the posters below do not move when the shelf comes.
        VStack(alignment: .leading, spacing: 10) {
          if sizeClass == .compact {
            ShelfHeader(title: "Reco_Main_Title")
            kindCapsules
              .padding(.horizontal, screenInset)
          } else {
            ShelfHeader(title: "Reco_Main_Title", accessory: AnyView(kindCapsules))
          }
          PosterShelf(title: nil, items: Array(MediaItem.skeletonMock().prefix(8)), isPlaceholder: true) {
            AppRoute.details($0)
          }
        }
        .disabled(true)
        .loadingPlaceholder(title: "Reco_Main_Title", identifier: "main.reco.loading")
        .transition(.opacity)
      } else if !store.shelves.isEmpty {
        VStack(alignment: .leading, spacing: 10) {
          // The kind switch as capsules (the picked one white): on the title row on iPad, on a row of its own on a
          // phone, where the title and three capsules do not fit side by side.
          if sizeClass == .compact {
            ShelfHeader(title: "Reco_Main_Title", seeAll: .recommendations, seeAllIdentifier: "main.reco.all")
            kindCapsules
              .padding(.horizontal, screenInset)
          } else {
            ShelfHeader(title: "Reco_Main_Title", seeAll: .recommendations, seeAllIdentifier: "main.reco.all",
                        accessory: AnyView(kindCapsules))
          }
          if items.isEmpty {
            Text("Reco_Nothing")
              .font(.subheadline)
              .foregroundStyle(Color.KinoPub.subtitle)
              .padding(.horizontal, screenInset)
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

  private var kindCapsules: some View {
    HStack(spacing: 8) {
      ForEach([(ContentKind.all, LocalizedStringKey("Reco_Kind_All")), (.movies, "Reco_Kind_Movies"),
               (.series, "Reco_Kind_Series")], id: \.0) { value, title in
        Button { kind = value } label: {
          Text(title)
            // A TV takes the kind chips' sizes (the touch ones are unreadable from the sofa).
            .font(.system(size: metrics.chipTextSize ?? (sizeClass == .compact ? 15 : 14), weight: .semibold))
            .foregroundStyle(kind == value ? Color.black : Color.KinoPub.text)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, metrics.chipPadding ?? 14)
            .frame(height: metrics.chipHeight ?? (sizeClass == .compact ? 34 : 30))
            .background(kind == value ? Color.white : Color(white: 0.165), in: Capsule())
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .chipButtonStyle()
        .accessibilityAddTraits(kind == value ? .isSelected : [])
      }
    }
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("main.reco.kind")
  }

  private struct TopUpKey: Hashable {
    let kind: ContentKind
    let ready: Bool
    let hasProfile: Bool
  }
}

/// «All ›» of the personal picks: every recommended title in a grid, with the same All / Movies / Series switch.
struct RecommendationsListView: View {
  @Environment(\.screenInset) private var screenInset
  private var store = RecommendationsStore.shared
  @AppStorage("mainRecoKind") private var kind: ContentKind = .all
  @Environment(\.horizontalSizeClass) private var sizeClass
  @Environment(\.chromeMetrics) private var metrics

  var body: some View {
    let isWall = metrics.showsWalls
    WallPage(title: Text("Reco_Main_Title"), firstArt: URL(string: store.items(kind: kind).first?.posters.medium ?? ""),
             art: PageArt.first(of: store.items(kind: kind)), hasArt: !store.items(kind: kind).isEmpty) {
      SegmentSwitch(values: [ContentKind.all, .movies, .series], selected: $kind, identifierPrefix: "recoList.kind") {
        switch $0 {
        case .all: "Reco_Kind_All"
        case .movies: "Reco_Kind_Movies"
        case .series: "Reco_Kind_Series"
        }
      }
    } content: {
      if !isWall {
      Picker("Reco_Main_Title", selection: $kind) {
        Text("Reco_Kind_All").tag(ContentKind.all)
        Text("Reco_Kind_Movies").tag(ContentKind.movies)
        Text("Reco_Kind_Series").tag(ContentKind.series)
      }
      .pickerStyle(.segmented)
      .padding(.horizontal, screenInset)
      .padding(.top, 8)
      .accessibilityIdentifier("recoList.kind")
      }
      let items = store.items(kind: kind)
      if items.isEmpty {
        Text("Reco_Nothing")
          .font(.subheadline)
          .foregroundStyle(Color.KinoPub.subtitle)
          .padding(.vertical, 40)
          .padding(.horizontal, screenInset)
      } else {
        LazyVGrid(columns: sizeClass == .compact || isWall ? PosterGrid.columns(sizeClass, metrics: metrics)
                                                 : [GridItem(.adaptive(minimum: 150), spacing: 14, alignment: .top)],
                  spacing: sizeClass == .compact || isWall ? PosterGrid.rowSpacing(sizeClass, metrics: metrics) : 18) {
          ForEach(items) { item in
            NavigationLink(value: AppRoute.details(item)) {
              ContentItemView(mediaItem: item).showsArtInFocus(item)
            }
              .cardButtonStyle()
              .opensTitle(item.id)
              .accessibilityIdentifier("recoList.card")
          }
        }
        .padding(.horizontal, isWall ? screenInset : 16)
        .padding(.vertical, isWall ? metrics.cardFocusRoom : 16)
      }
    }
    .navigationTitle("Reco_Main_Title")
    .inlineNavigationTitle()
    .accessibilityIdentifier("recoList")
  }
}

/// DEBUG only, for UI tests: whether the first shelves of this launch came from the saved snapshot or were computed.
/// Sits in an overlay of the zero-height anchor, so it takes no room.
private struct RecoSourceMarker: View {
  let source: RecommendationsStore.FirstShelvesSource?

  var body: some View {
    #if DEBUG
    if let source {
      Color.clear.frame(width: 1, height: 1)
        .accessibilityElement()
        .accessibilityIdentifier("main.reco.source.\(source.rawValue)")
    }
    #endif
  }
}
