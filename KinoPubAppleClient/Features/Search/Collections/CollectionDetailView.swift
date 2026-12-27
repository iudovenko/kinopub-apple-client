//
//  CollectionDetailView.swift
//  KinoPubAppleClient
//

import SwiftUI
import KinoPubUI
import KinoPubBackend

/// Keeps the collection header up to date with what `/v1/collections/view` returns.
@MainActor
@Observable
final class CollectionInfo {
  var collection: MediaCollection
  init(_ collection: MediaCollection) { self.collection = collection }
}

/// A collection: header with poster, title and counters, then its items.
struct CollectionDetailView: View {

  @State private var info: CollectionInfo
  @State private var paged: PagedItemsModel

  init(collection: MediaCollection, content: VideoContentService) {
    let info = CollectionInfo(collection)
    _info = State(wrappedValue: info)
    _paged = State(wrappedValue: PagedItemsModel(emptyIsFailure: true) { page in
      let view = try await content.fetchCollection(id: collection.id, page: page)
      if let loaded = view.collection {
        await MainActor.run { info.collection = loaded }
      }
      return ItemsPage(items: view.items, pagination: view.pagination)
    })
  }

  var body: some View {
    PagedItemsGridView(model: paged, errorIdentifier: "collectionDetail.error", title: Text(verbatim: info.collection.title),
                       subtitle: Self.counters(info.collection), cover: URL(string: info.collection.posterURL ?? ""),
                       art: PageArt(info.collection)) {
      EmptyView()
    } header: {
      CollectionHeader(collection: info.collection)
    }
    .navigationTitle(info.collection.title)
    .inlineNavigationTitle()
  }

  /// «👥 1,2 тыс.   👁 40 тыс.» as one text.
  private static func counters(_ collection: MediaCollection) -> Text? {
    var parts: [Text] = []
    if let watchers = collection.watchers, watchers > 0 { parts.append(Text("\(Image(systemName: "person.2")) \(watchers.compactCount)")) }
    if let views = collection.views, views > 0 { parts.append(Text("\(Image(systemName: "eye")) \(views.compactCount)")) }
    guard let first = parts.first else { return nil }
    return parts.count == 1 ? first : Text("\(first)    \(parts[1])")
  }
}

private struct CollectionHeader: View {
  @Environment(\.screenInset) private var screenInset
  let collection: MediaCollection

  var body: some View {
    HStack(alignment: .top, spacing: 16) {
      Color.KinoPub.skeleton
        .frame(width: 120, height: 120)
        .overlay {
          CachedImage(url: URL(string: collection.posterURL ?? "")) { phase in
            if case .success(let image) = phase {
              image.resizable().scaledToFill()
            } else {
              Image(systemName: "rectangle.stack").font(.title).foregroundStyle(.secondary)
            }
          }
        }
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
      VStack(alignment: .leading, spacing: 8) {
        Text(collection.title)
          .font(.title2.weight(.bold))
          .foregroundStyle(Color.KinoPub.text)
        HStack(spacing: 14) {
          if let watchers = collection.watchers, watchers > 0 {
            Label(watchers.compactCount, systemImage: "person.2")
          }
          if let views = collection.views, views > 0 {
            Label(views.compactCount, systemImage: "eye")
          }
        }
        .font(.subheadline)
        .foregroundStyle(Color.KinoPub.subtitle)
      }
      Spacer(minLength: 0)
    }
    .padding(.horizontal, screenInset)
    .padding(.top, 12)
  }
}

/// Items of a genre via `/v1/items?genre=` with a sort menu.
struct GenreItemsView: View {

  let title: String
  let genreIds: [Int]
  let content: VideoContentService
  @Environment(\.chromeMetrics) private var metrics
  @State private var sort: ItemsSort = .updated
  @State private var paged: PagedItemsModel

  init(title: String, genreIds: [Int], content: VideoContentService) {
    self.title = title
    self.genreIds = genreIds
    self.content = content
    _paged = State(wrappedValue: Self.model(genreIds: genreIds, sort: .updated, content: content))
  }

  var body: some View {
    PagedItemsGridView(model: paged, errorIdentifier: "genreItems.error", title: Text(verbatim: title)) {
      sortMenu { WallMenuLabel(title: sort.label) }
    } header: {
      EmptyView()
    }
    .onChange(of: sort) { paged = Self.model(genreIds: genreIds, sort: sort, content: content) }
    .navigationTitle(title)
    .inlineNavigationTitle()
    .toolbar {
      // Over a page's art the order is on the art itself.
      if !metrics.showsArtHeaders {
        ToolbarItem(placement: .primaryTrailing) {
          sortMenu { Image(systemName: "arrow.up.arrow.down") }
        }
      }
    }
  }

  private func sortMenu(@ViewBuilder label: () -> some View) -> some View {
    Menu {
      Picker("Sort_Title", selection: $sort) {
        ForEach(ItemsSort.allCases) { sort in
          Text(sort.label).tag(sort)
        }
      }
    } label: {
      label()
    }
    .accessibilityIdentifier("genreItems.sort")
  }

  private static func model(genreIds: [Int], sort: ItemsSort, content: VideoContentService) -> PagedItemsModel {
    PagedItemsModel(emptyIsFailure: true) { page in
      try await content.discoverItems(type: nil, genreIds: genreIds, countryIds: [], year: nil,
                                      sort: sort, descending: sort != .title, page: page)
    }
  }
}
