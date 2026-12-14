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

  @StateObject private var loader = ShelfLoader<[MediaCollection]>()
  let content: VideoContentService
  /// Changes on pull-to-refresh.
  var reloadToken = 0

  var body: some View {
    VStack(spacing: 0) {
      Color.clear.frame(height: 0)
        .task(id: reloadToken) {
          await loader.load(label: "collections", token: reloadToken) {
            try await content.fetchCollections(title: nil, sort: .watchers, descending: true, page: nil).items
          }
        }
      if let collections = loader.value, !collections.isEmpty {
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
      }
    }
  }
}
