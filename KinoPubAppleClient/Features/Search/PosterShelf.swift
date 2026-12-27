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
  var seeAllIdentifier: String?
  /// Leading / trailing inset of the header and the first poster (the title page lines them up with its text).
  var inset: CGFloat?
  @Environment(\.screenInset) private var screenInset
  @Environment(\.chromeMetrics) private var metrics
  @Environment(\.focusedArt) private var focusedArt
  /// Posters without names under them (the title page's «Похожее», as in the mockup).
  var postersOnly = false
  /// The remote's Play button on a poster (a TV); a press still opens the page.
  var onPlay: ((MediaItem) -> Void)?
  /// The original title under the Russian one (Discover), not the kind (Home).
  var originalTitles = false

  init(title: LocalizedStringKey?, subtitle: Text? = nil, items: [MediaItem], isPlaceholder: Bool = false,
       seeAll: AppRoute? = nil, seeAllIdentifier: String? = nil, inset: CGFloat? = nil, postersOnly: Bool = false,
       originalTitles: Bool = false,
       onPlay: ((MediaItem) -> Void)? = nil, route: @escaping (MediaItem) -> Route) {
    self.inset = inset
    self.onPlay = onPlay
    self.postersOnly = postersOnly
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
        ShelfHeader(title: title, subtitle: subtitle, seeAll: seeAll, seeAllIdentifier: seeAllIdentifier, inset: inset ?? screenInset,
                    cardsWidth: CGFloat(items.count) * (metrics.posterWidth + metrics.cardSpacing))
      }
      ScrollView(.horizontal) {
        LazyHStack(alignment: .top, spacing: metrics.cardSpacing) {
          ForEach(items) { item in
            if isPlaceholder {
              poster(item)
            } else {
              NavigationLink(value: route(item)) {
                poster(item)
                  .reportsShelfFocus()
                  .onButtonFocus { focusedArt?.show(URL(string: item.posters.medium)) }
              }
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
      .scrollDisabled(isPlaceholder)
      .accessibilityHidden(isPlaceholder)
    }
    .padding(.bottom, 6)
    .shelfArea()
    // Nothing gives the page its colours yet: the first shelf does (without a remote there is no card in focus).
    .onChange(of: isPlaceholder ? nil : items.first?.id, initial: true) {
      guard !metrics.isFocusDriven, !isPlaceholder, let focusedArt, focusedArt.url == nil, let first = items.first else { return }
      focusedArt.show(URL(string: first.posters.medium))
    }
  }

  private func poster(_ item: MediaItem) -> some View {
    ContentItemView(mediaItem: item, showsTitle: !postersOnly, showsOriginalTitle: originalTitles)
      .frame(width: metrics.posterWidth)
  }
}
