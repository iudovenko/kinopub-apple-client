//
//  PersonFilmographyView.swift
//  KinoPubAppleClient
//

import SwiftUI
import KinoPubBackend

/// Titles of one actor / director, found by searching their name and keeping exact matches.
struct PersonFilmographyView: View {

  let query: PersonQuery
  @StateObject private var paged: PagedItemsModel

  init(query: PersonQuery, content: VideoContentService) {
    self.query = query
    _paged = StateObject(wrappedValue: PagedItemsModel { _ in
      // One logical page: the client-side filter already reads a few search pages.
      ItemsPage(items: try await content.fetchFilmography(query), pagination: nil)
    })
  }

  var body: some View {
    PagedItemsGridView(model: paged) {
      Text(query.role == .director ? "Person_Director" : "Person_Actor")
        .font(.subheadline)
        .foregroundStyle(Color.KinoPub.subtitle)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }
    .accessibilityIdentifier("person.grid")
    .navigationTitle(query.name)
    .navigationBarTitleDisplayMode(.inline)
  }
}
