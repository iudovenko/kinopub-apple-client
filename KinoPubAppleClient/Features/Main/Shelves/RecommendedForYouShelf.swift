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
  @FocusState private var focusedKind: ContentKind?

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
              // A TV: the header row is one focus area, so Up from any poster reaches it (from the left ones the
              // nearest thing up was «Новые серии», over the capsules), and coming in lands on the picked kind, which
              // then switches nothing.
              .defaultFocus($focusedKind, kind, priority: .userInitiated)
              .focusGroup()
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
        .shelfArea()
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
            // A TV keeps white for the focus: its picked capsule is translucent (`chipSelection`).
            .foregroundStyle(kind == value && !metrics.focusPaintsChipsWhite ? Color.black : Color.KinoPub.text)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, metrics.chipPadding ?? 14)
            .frame(height: metrics.chipHeight ?? (sizeClass == .compact ? 34 : 30))
            // Translucent on a TV: the focus draws its white capsule under the label, and an opaque fill hid it (the
            // focused chip was a dark capsule with dark text).
            .background(kind == value ? Color.white.opacity(metrics.focusPaintsChipsWhite ? 0.24 : 1)
                          : (metrics.focusPaintsChipsWhite ? Color.white.opacity(0.1) : Color(white: 0.165)),
                        in: Capsule())
            .frame(minHeight: 44)
            .contentShape(Rectangle())
            // The kind switch is part of its shelf: in focus, the shelf keeps its «Все ›».
            .reportsShelfFocus()
            // A TV: the kind the focus rests on is picked, as the system's top tabs (docs/specs/tvos-1.3-ux.md).
            .selectsOnFocus(isSelected: kind == value) { kind = value }
        }
        .chipButtonStyle()
        .focused($focusedKind, equals: value)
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
/// The shared `WallPage`: a TV names it in big letters with the switch at the far end; elsewhere the navigation bar
/// names it and the switch (the other «Все ›» lists' compact segment) is pinned under the bar, as Library's
/// segments: the scroll edge effect then runs under the bar's title too (on an iPad the title sits a row below the
/// tab bar, and without a bar under it it floated alone over the posters). docs/specs/reco-list-ipad.md.
struct RecommendationsListView: View {
  @Environment(\.screenInset) private var screenInset
  private var store = RecommendationsStore.shared
  @AppStorage("mainRecoKind") private var kind: ContentKind = .all
  @Environment(\.horizontalSizeClass) private var sizeClass
  @Environment(\.chromeMetrics) private var metrics

  private var isWall: Bool { metrics.wallTitleSize != nil }

  var body: some View {
    let items = store.items(kind: kind)
    WallPage(title: Text("Reco_Main_Title"),
             subtitle: items.isEmpty ? nil : Text("Bookmark_ItemsCount \(items.count)"),
             controls: { kindSegment }) {
      list(items)
    }
    // On the page, not over the bar: there it took the place of the segment's own identifier.
    .accessibilityIdentifier("recoList")
    .safeAreaBar(edge: .top, spacing: 0) {
      if !isWall {
        kindSegment
          .padding(.horizontal, screenInset)
          .padding(.vertical, 6)
          .frame(maxWidth: .infinity, alignment: .leading)
          // Up under the bar's title and the tab bar: a dark backing for the title and the segment over the scrolled
          // posters (the app's soft edge fade left them as bare text over bright art; a hard edge drew a light grey
          // band on a phone).
          .background(Color.KinoPub.background.opacity(0.92).ignoresSafeArea(edges: .top))
      }
    }
    .navigationTitle("Reco_Main_Title")
    // Small: a big title under the pinned segment's edge effect came out blurred on a phone.
    .inlineNavigationTitle()
  }

  private var kindSegment: some View {
    PillSegment(selected: $kind, options: [
      .init(value: .all, title: "Reco_Kind_All", identifier: "all"),
      .init(value: .movies, title: "Reco_Kind_Movies", identifier: "movies"),
      .init(value: .series, title: "Reco_Kind_Series", identifier: "series"),
    ], identifierPrefix: "recoList.kind.")
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("recoList.kind")
  }

  /// The grid of `PagedItemsGridView`: the same columns and spacing as the other «Все ›» lists.
  @ViewBuilder
  private func list(_ items: [MediaItem]) -> some View {
    if items.isEmpty {
      Text("Reco_Nothing")
        .font(.subheadline)
        .foregroundStyle(Color.KinoPub.subtitle)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
    } else if isWall {
      // The screen's margins at the sides (the wall runs under the overscan margin) and room for the focus lift.
      grid(items, spacing: PosterGrid.rowSpacing(sizeClass, metrics: metrics))
        .padding(.horizontal, screenInset)
        .padding(.top, metrics.cardFocusRoom)
    } else {
      grid(items, spacing: 22)
        .padding(16)
    }
  }

  private func grid(_ items: [MediaItem], spacing: CGFloat) -> some View {
    LazyVGrid(columns: PosterGrid.columns(sizeClass, metrics: metrics), spacing: spacing) {
      ForEach(items) { item in
        NavigationLink(value: AppRoute.details(item)) { ContentItemView(mediaItem: item) }
          .cardButtonStyle()
          .opensTitle(item.id)
          .accessibilityIdentifier("recoList.card")
      }
    }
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
