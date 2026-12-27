//
//  PersonFilmographyView.swift
//  KinoPubAppleClient
//

import SwiftUI
import KinoPubUI
import KinoPubBackend

/// Titles of one actor / director, found by searching their name and keeping exact matches.
struct PersonFilmographyView: View {
  @Environment(\.screenInset) private var screenInset

  let query: PersonQuery
  @State private var paged: PagedItemsModel

  init(query: PersonQuery, content: VideoContentService) {
    self.query = query
    _paged = State(wrappedValue: PagedItemsModel { _ in
      // One logical page: the client-side filter already reads a few search pages.
      ItemsPage(items: try await content.fetchFilmography(query), pagination: nil)
    })
  }

  var body: some View {
    let role = Text(query.role == .director ? "Person_Director" : "Person_Actor")
    PagedItemsGridView(model: paged, title: Text(verbatim: query.name), subtitle: role) {
      EmptyView()
    } header: {
      role
        .font(.subheadline)
        .foregroundStyle(Color.KinoPub.subtitle)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, screenInset)
        .padding(.top, 8)
    }
    .accessibilityIdentifier("person.grid")
    .navigationTitle(query.name)
    .inlineNavigationTitle()
  }
}
