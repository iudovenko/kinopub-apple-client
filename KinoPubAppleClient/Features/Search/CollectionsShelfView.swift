//
//  CollectionsShelfView.swift
//  KinoPubAppleClient
//

import SwiftUI
import KinoPubUI
import KinoPubBackend
import KinoPubLogging
import OSLog


struct CollectionsShelfView: View {
  @Environment(\.horizontalSizeClass) private var sizeClass

  @State private var loader = ShelfLoader<[MediaCollection]>(snapshot: .init(name: "discover.collections", maxAge: 7 * 24 * 3600), freshFor: 3600)
  let content: VideoContentService
  /// Changes on pull-to-refresh.
  var reloadToken = 0
  @State private var retryCount = 0
  private var token: Int { reloadToken &+ retryCount &* 1000 }

  var body: some View {
    VStack(spacing: 0) {
      Color.clear.frame(height: 0)
        .task(id: token) {
          await loader.load(label: "collections", token: token) {
            var list = try await content.fetchCollections(title: nil, sort: .views, descending: true, page: nil).items
            // The collection of the season may not be among the most viewed: look it up by title.
            if let theme = SeasonalTheme.current(.now), theme.pick(from: list) == nil {
              var found: [MediaCollection] = []
              for keyword in theme.keywords.prefix(2) {
                found += (try? await content.fetchCollections(title: keyword, sort: .views, descending: true, page: nil).items) ?? []
              }
              if !found.isEmpty { list = DiscoverFeed.merge(seasonal: found, into: list) }
            }
            return list
          }
        }
      if loader.failed {
        ShelfRetryRow(title: "Shelf_Collections", identifier: "discover.collections.error") { retryCount += 1 }
      } else if loader.value == nil, loader.isLoading {
        ShelfPlaceholder(identifier: "discover.collections.loading", height: 150)
      } else if let collections = loader.value, !collections.isEmpty {
        if let hero = DiscoverFeed.hero(from: collections) {
          SeasonalHeroView(collection: hero.collection, theme: hero.theme)
            .padding(.bottom, 14)
        }
        VStack(alignment: .leading, spacing: 10) {
          NavigationLink(value: AppRoute.collections) {
            HStack(spacing: 6) {
              Text("Shelf_Collections").font(.title3.weight(.semibold))
              Spacer()
              Text("Collections_All").font(.subheadline)
              Image(systemName: "chevron.right").font(.subheadline.weight(.semibold))
            }
            .foregroundStyle(Color.KinoPub.text)
            .padding(.horizontal, 16)
          }
          .buttonStyle(.plain)
          ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(spacing: 14) {
              ForEach(collections) { collection in
                NavigationLink(value: AppRoute.collection(collection)) {
                  CollectionCard(collection: collection)
                    .containerRelativeFrame(.horizontal) { length, _ in
                      min(max(length / (sizeClass == .compact ? 1.6 : 3.5), 220), 340)
                    }
                }
                .buttonStyle(.plain)
              }
            }
            .padding(.horizontal, 16)
          }
          .scrollClipDisabled()
        }
        .padding(.bottom, 12)
        .accessibilityIdentifier("discover.collections")
      }
    }
  }
}
