//
//  PosterShelf.swift
//  KinoPubAppleClient
//

import SwiftUI
import KinoPubUI
import KinoPubBackend
import KinoPubLogging
import OSLog


/// Titled horizontal row of posters. `route` makes it usable in any navigation stack (Search and Main register
/// different route types). `isPlaceholder` shows skeleton posters that cannot be tapped.
struct PosterShelf<Route: Hashable>: View {
  @Environment(\.horizontalSizeClass) private var sizeClass
  let title: LocalizedStringKey?
  var subtitle: Text?
  let items: [MediaItem]
  var isPlaceholder = false
  let route: (MediaItem) -> Route
  var seeAll: AppRoute?
  /// «Все ›» that is not a pushed screen (a bookmark folder on Home).
  var seeAllAction: (() -> Void)?
  var seeAllIdentifier: String?
  /// Leading / trailing inset of the header and the first poster (the title page lines them up with its text).
  var inset: CGFloat?
  @Environment(\.screenInset) private var screenInset
  @Environment(\.chromeMetrics) private var metrics
  /// The original title under the Russian one (Discover), not the kind (Home).
  var originalTitles = false
  /// The remote's Play button on a poster (a TV); a press still opens the page.
  var onPlay: ((MediaItem) -> Void)?

  init(title: LocalizedStringKey?, subtitle: Text? = nil, items: [MediaItem], isPlaceholder: Bool = false,
       seeAll: AppRoute? = nil, seeAllAction: (() -> Void)? = nil, seeAllIdentifier: String? = nil, inset: CGFloat? = nil,
       originalTitles: Bool = false, onPlay: ((MediaItem) -> Void)? = nil, route: @escaping (MediaItem) -> Route) {
    self.inset = inset
    self.seeAllAction = seeAllAction
    self.onPlay = onPlay
    self.originalTitles = originalTitles
    self.seeAll = seeAll
    self.seeAllIdentifier = seeAllIdentifier
    self.title = title
    self.subtitle = subtitle
    self.items = items
    self.isPlaceholder = isPlaceholder
    self.route = route
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      if let title {
        ShelfHeader(title: title, subtitle: subtitle, seeAll: seeAll, seeAllAction: seeAllAction, seeAllIdentifier: seeAllIdentifier, inset: inset ?? screenInset,
                    cardsWidth: CGFloat(items.count) * (metrics.posterWidth + metrics.cardSpacing))
      }
      ScrollView(.horizontal) {
        LazyHStack(alignment: .top, spacing: metrics.cardSpacing) {
          ForEach(items) { item in
            if isPlaceholder {
              poster(item)
            } else {
              NavigationLink(value: route(item)) { poster(item).reportsShelfFocus() }
                .cardButtonStyle()
                .opensTitle(item.id)
                .onPlayButton(onPlay.map { play in { play(item) } })
            }
          }
        }
        .padding(.horizontal, inset ?? screenInset)
        .padding(.top, metrics.cardFocusRoom)
      }
      .scrollIndicators(.never)
      .shelfScrollClip()
      // A TV: the whole row is one focus area. Down from the right end of a long shelf lands in a short one under it
      // («Избранное» with two titles), instead of skipping it for the next shelf that has a card below.
      .focusGroup()
      .scrollDisabled(isPlaceholder)
      .accessibilityHidden(isPlaceholder)
    }
    .padding(.bottom, 6)
    // Without a title the shelf is part of a caller's area (its header is above, e.g. «Рекомендуем вам»).
    .shelfArea(title != nil)
  }

  private func poster(_ item: MediaItem) -> some View {
    ContentItemView(mediaItem: item, showsOriginalTitle: originalTitles)
      .frame(width: metrics.posterWidth)
  }
}
