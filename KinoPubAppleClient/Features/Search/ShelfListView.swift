//
//  ShelfListView.swift
//  KinoPubAppleClient
//
//  «All ›» of a Discover shelf: the full paged list. The API needs a content type for these lists, so the screen
//  has a Movies / Series switch (remembered per shelf). It has skeletons, an error with Retry and pagination from
//  `PagedItemsGridView`; an empty first page counts as a failure (a sick server), never as «nothing found».
//

import SwiftUI
import KinoPubUI
import KinoPubBackend

struct ShelfListView: View {
  @Environment(\.screenInset) private var screenInset
  let shortcut: MediaShortcut
  let content: VideoContentService
  @AppStorage private var typeRaw: String

  init(shortcut: MediaShortcut, content: VideoContentService) {
    self.shortcut = shortcut
    self.content = content
    _typeRaw = AppStorage(wrappedValue: MediaType.movie.rawValue, "shelfList.\(shortcut.rawValue).type")
  }

  private var type: MediaType { MediaType(rawValue: typeRaw) == .serial ? .serial : .movie }

  var body: some View {
    ShelfListGrid(shortcut: shortcut, type: type, content: content) {
      Picker("Shelf_All", selection: $typeRaw) {
        Text("Shelf_Movies").tag(MediaType.movie.rawValue)
        Text("Shelf_Series").tag(MediaType.serial.rawValue)
      }
      .pickerStyle(.segmented)
      .padding(.horizontal, screenInset)
      .padding(.vertical, 8)
      .accessibilityIdentifier("shelfList.type")
    }
    .id(type) // another type: a fresh model, a fresh first page
    .background(Color.KinoPub.background)
    .navigationTitle(title)
    .navigationBarTitleDisplayMode(.inline)
    .accessibilityIdentifier("shelfList.\(shortcut.rawValue)")
  }

  private var title: LocalizedStringKey {
    switch shortcut {
    case .hot: "Shelf_Hot"
    case .fresh: "Shelf_Fresh"
    case .popular: "Shelf_Popular"
    }
  }
}

private struct ShelfListGrid<Header: View>: View {
  @State private var paged: PagedItemsModel
  @ViewBuilder let header: () -> Header

  init(shortcut: MediaShortcut, type: MediaType, content: VideoContentService, @ViewBuilder header: @escaping () -> Header) {
    self.header = header
    _paged = State(wrappedValue: PagedItemsModel(emptyIsFailure: true) { page in
      let result = try await content.fetch(shortcut: shortcut, contentType: type, page: page)
      return ItemsPage(items: result.items, pagination: result.pagination)
    })
  }

  var body: some View {
    PagedItemsGridView(model: paged, errorIdentifier: "shelfList.error", header: header)
  }
}
