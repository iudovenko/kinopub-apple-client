//
//  GenresShelfView.swift
//  KinoPubAppleClient
//

import SwiftUI
import KinoPubUI
import KinoPubBackend
import KinoPubLogging
import OSLog


struct GenresShelfView: View {

  @State private var loader = ShelfLoader<[GenreGroup]>(snapshot: .init(name: "discover.genres", maxAge: 14 * 24 * 3600), freshFor: 24 * 3600)
  let content: VideoContentService
  /// Changes on pull-to-refresh.
  var reloadToken = 0
  @State private var retryCount = 0
  private var token: Int { reloadToken &+ retryCount &* 1000 }

  @ScaledMetric(relativeTo: .subheadline) private var rowHeight: CGFloat = 48

  private var rows: [GridItem] { [GridItem(.fixed(rowHeight), spacing: 10), GridItem(.fixed(rowHeight), spacing: 10)] }

  var body: some View {
    VStack(spacing: 0) {
      Color.clear.frame(height: 0)
        .task(id: token) {
          await loader.load(label: "genres", token: token) { GenreGroup.group(try await SharedGenres.fetch(using: content)) }
        }
      if loader.failed {
        ShelfRetryRow(title: "Shelf_Genres", identifier: "discover.genres.error") { retryCount += 1 }
      } else if loader.value == nil, loader.isLoading {
        ShelfPlaceholder(identifier: "discover.genres.loading", height: 80)
      } else if let groups = loader.value, !groups.isEmpty {
        VStack(alignment: .leading, spacing: 10) {
          ShelfHeader(title: "Shelf_Genres", seeAll: .genres, seeAllIdentifier: "discover.genres.all")
          ScrollView(.horizontal, showsIndicators: false) {
            LazyHGrid(rows: rows, spacing: 10) {
              ForEach(groups) { group in
                NavigationLink(value: AppRoute.genre(title: group.title, ids: group.ids)) {
                  Text(group.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.KinoPub.text)
                    .lineLimit(1)
                    .padding(.horizontal, 18)
                    .frame(minWidth: 110, maxHeight: .infinity)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(.plain)
              }
            }
            .padding(.horizontal, 16)
          }
          .frame(height: rowHeight * 2 + 10)
        }
        .padding(.bottom, 12)
      }
    }
  }
}
