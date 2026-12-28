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
  @Environment(\.screenInset) private var screenInset
  @Environment(\.horizontalSizeClass) private var sizeClass
  @Environment(\.chromeMetrics) private var metrics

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
            try await content.fetchCollections(title: nil, sort: .views, descending: true, page: nil).items
          }
        }
      if loader.failed {
        ShelfRetryRow(title: "Shelf_Collections", identifier: "discover.collections.error") { retryCount += 1 }
      } else if loader.value == nil, loader.isLoading {
        ShelfPlaceholder(identifier: "discover.collections.loading", height: 100)
      } else if let collections = loader.value, !collections.isEmpty {
        VStack(alignment: .leading, spacing: 10) {
          ShelfHeader(title: "Shelf_Collections", seeAll: .collections, seeAllIdentifier: "discover.collections.all")
          ScrollView(.horizontal) {
            LazyHStack(alignment: .top, spacing: metrics.cardSpacing) {
              ForEach(collections) { collection in
                if metrics.collectionCaptionBelow {
                  // A TV: the 16:9 cover lifts in focus, the name and the views stay under it.
                  NavigationLink(value: AppRoute.collection(collection)) {
                    CollectionCaptionCard(collection: collection)
                      .reportsShelfFocus()
                      .showsArtInFocus(URL(string: collection.posterURL ?? ""))
                  }
                  .cardButtonStyle()
                } else {
                  NavigationLink(value: AppRoute.collection(collection)) {
                    CollectionRowCard(collection: collection)
                      .containerRelativeFrame(.horizontal) { length, _ in
                        // Three across an iPad (as in the mockup), one and a bit on a phone.
                        metrics.collectionCardWidth ?? (sizeClass == .compact ? length / 1.25 : (length - 32 - 28) / 3)
                      }
                      .reportsShelfFocus()
                      .showsArtInFocus(URL(string: collection.posterURL ?? ""))
                  }
                  .buttonStyle(.plain)
                }
              }
            }
            .padding(.horizontal, screenInset)
            .padding(.top, metrics.cardFocusRoom)
          }
          .scrollIndicators(.never)
          .shelfScrollClip()
        }
        .padding(.bottom, 6)
        .shelfArea()
        .accessibilityIdentifier("discover.collections")
      }
    }
  }
}
