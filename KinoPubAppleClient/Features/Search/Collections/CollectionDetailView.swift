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
      #if DEBUG
      if let fixture = DesignFixtures.collectionItems(id: collection.id) { return ItemsPage(items: fixture, pagination: nil) }
      #endif
      let view = try await content.fetchCollection(id: collection.id, page: page)
      if let loaded = view.collection {
        await MainActor.run { info.collection = loaded }
      }
      return ItemsPage(items: view.items, pagination: view.pagination)
    })
  }

  var body: some View {
    // A TV: a wall named after the collection, «👁 10 тыс.» before the count (its own header would name it twice).
    PagedItemsGridView(model: paged, errorIdentifier: "collectionDetail.error",
                       wallTitle: Text(verbatim: info.collection.title), wallCaption: Self.views(info.collection)) {
      CollectionHeader(collection: info.collection)
    }
    .navigationTitle(info.collection.title)
    .inlineNavigationTitle()
  }

  private static func views(_ collection: MediaCollection) -> Text? {
    guard let views = collection.views, views > 0 else { return nil }
    return Text(Image(systemName: "eye")) + Text(verbatim: " " + views.compactCount)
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
  @State private var sort: ItemsSort = .updated
  @Environment(\.chromeMetrics) private var metrics

  var body: some View {
    // Another sort: a fresh model under the same page, so on a TV the focus stays on the sort menu. A TV shows the
    // genre as a wall with the sort at its far end (its navigation bar, with the toolbar, is hidden).
    GenreItemsGrid(genreIds: genreIds, sort: sort, content: content,
                   wallTitle: metrics.wallTitleSize == nil ? nil : Text(verbatim: title)) {
      Menu {
        sortPicker
      } label: {
        WallMenuLabel(title: sort.label)
      }
      .accessibilityIdentifier("genreItems.sort")
    }
    .navigationTitle(title)
    .inlineNavigationTitle()
    .toolbar {
      ToolbarItem(placement: .primaryTrailing) {
        Menu {
          sortPicker
        } label: {
          Image(systemName: "arrow.up.arrow.down")
        }
      }
    }
  }

  private var sortPicker: some View {
    Picker("Sort_Title", selection: $sort) {
      ForEach(ItemsSort.allCases) { sort in
        Text(sort.label).tag(sort)
      }
    }
  }
}

private struct GenreItemsGrid<Controls: View>: View {
  let genreIds: [Int]
  let sort: ItemsSort
  let content: VideoContentService
  let wallTitle: Text?
  @ViewBuilder let controls: () -> Controls
  @State private var paged: PagedItemsModel

  init(genreIds: [Int], sort: ItemsSort, content: VideoContentService, wallTitle: Text?,
       @ViewBuilder controls: @escaping () -> Controls) {
    self.genreIds = genreIds
    self.sort = sort
    self.content = content
    self.wallTitle = wallTitle
    self.controls = controls
    _paged = State(wrappedValue: Self.model(genreIds: genreIds, sort: sort, content: content))
  }

  var body: some View {
    PagedItemsGridView(model: paged, errorIdentifier: "genreItems.error", wallTitle: wallTitle, controls: controls) {
      EmptyView()
    }
      .onChange(of: sort) { paged = Self.model(genreIds: genreIds, sort: sort, content: content) }
  }

  private static func model(genreIds: [Int], sort: ItemsSort, content: VideoContentService) -> PagedItemsModel {
    PagedItemsModel(emptyIsFailure: true) { page in
      try await content.discoverItems(type: nil, genreIds: genreIds, countryIds: [], year: nil,
                                      sort: sort, descending: sort != .title, page: page)
    }
  }
}
