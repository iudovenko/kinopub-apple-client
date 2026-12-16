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
  /// Posters without names under them (the title page's «Похожее», as in the mockup).
  var postersOnly = false
  /// The original title under the Russian one (Discover), not the kind (Home).
  var originalTitles = false

  init(title: LocalizedStringKey?, subtitle: Text? = nil, items: [MediaItem], isPlaceholder: Bool = false,
       seeAll: AppRoute? = nil, seeAllIdentifier: String? = nil, inset: CGFloat? = nil, postersOnly: Bool = false,
       originalTitles: Bool = false, route: @escaping (MediaItem) -> Route) {
    self.inset = inset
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
        ShelfHeader(title: title, subtitle: subtitle, seeAll: seeAll, seeAllIdentifier: seeAllIdentifier, inset: inset ?? screenInset)
      }
      ScrollView(.horizontal, showsIndicators: false) {
        LazyHStack(alignment: .top, spacing: 14) {
          ForEach(items) { item in
            if isPlaceholder {
              poster(item)
            } else {
              NavigationLink(value: route(item)) { poster(item) }
                .buttonStyle(.plain)
            }
          }
        }
        .padding(.horizontal, inset ?? screenInset)
      }
      .shelfScrollClip()
      .scrollDisabled(isPlaceholder)
      .accessibilityHidden(isPlaceholder)
    }
    .padding(.bottom, 6)
  }

  private func poster(_ item: MediaItem) -> some View {
    ContentItemView(mediaItem: item, showsTitle: !postersOnly, showsOriginalTitle: originalTitles)
      .containerRelativeFrame(.horizontal) { length, _ in PosterShelfWidth.width(length, sizeClass) }
  }
}

/// How wide a shelf poster is: 132 pt on an iPad (seven and a peek in landscape, five and a peek in portrait, room
/// for «КП 8,0  IMDb 8,7» on one line, as in the ratings mockup), about three across a phone.
enum PosterShelfWidth {
  static func width(_ length: CGFloat, _ sizeClass: UserInterfaceSizeClass?) -> CGFloat {
    // Phone too: 132 pt is two and a half posters across, wide enough for both scores on one line.
    132
  }
}
