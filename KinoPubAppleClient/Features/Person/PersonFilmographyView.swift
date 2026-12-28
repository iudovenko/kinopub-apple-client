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
      #if DEBUG
      if let fixture = DesignFixtures.filmography(query) { return ItemsPage(items: fixture, pagination: nil) }
      #endif
      // One logical page: the client-side filter already reads a few search pages.
      return ItemsPage(items: try await content.fetchFilmography(query), pagination: nil)
    })
  }

  var body: some View {
    // A TV: a wall like the other «Все ›» pages, the name in big letters and «Актёр · 12 тайтлов» under it.
    PagedItemsGridView(model: paged, wallTitle: Text(verbatim: query.name), wallCaption: roleText) {
      roleText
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

  private var roleText: Text { Text(query.role == .director ? "Person_Director" : "Person_Actor") }
}
