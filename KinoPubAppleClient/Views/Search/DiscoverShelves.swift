//
//  DiscoverShelves.swift
//  KinoPubAppleClient
//

import SwiftUI
import KinoPubUI
import KinoPubBackend

// MARK: - Fresh / popular

/// Horizontal poster shelf for `/v1/items/fresh|popular`. Renders nothing while empty or unavailable.
struct ItemsShelfView: View {

  @StateObject private var loader = ShelfLoader<[MediaItem]>()
  let title: LocalizedStringKey
  let shortcut: MediaShortcut
  let content: VideoContentService

  var body: some View {
    VStack(spacing: 0) {
      Color.clear.frame(height: 0)
        .task { await load() }
      if let items = loader.value, !items.isEmpty {
        PosterShelf(title: title, items: items)
      }
    }
  }

  private func load() async {
    await loader.load(label: "\(shortcut.rawValue)") {
      var page = try await content.fetchShelf(shortcut: shortcut, type: nil)
      if page.items.isEmpty {
        // Not sure the API accepts a missing type: fall back to movies.
        page = try await content.fetchShelf(shortcut: shortcut, type: .movie)
      }
      return Array(page.items.prefix(20))
    }
  }
}

struct PosterShelf: View {
  @Environment(\.horizontalSizeClass) private var sizeClass
  let title: LocalizedStringKey
  let items: [MediaItem]

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      ShelfHeader(title: title)
      ScrollView(.horizontal, showsIndicators: false) {
        LazyHStack(alignment: .top, spacing: 14) {
          ForEach(items) { item in
            NavigationLink(value: SearchRoutes.details(item)) {
              ContentItemView(mediaItem: item)
                .containerRelativeFrame(.horizontal) { length, _ in
                  min(max(length / (sizeClass == .compact ? 2.8 : 6.5), 120), 200)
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

// MARK: - Similar

/// "Similar to what you watched": `/v1/items/similar` for the latest history titles. Skipped silently on any failure.
struct SimilarShelfView: View {

  @StateObject private var loader = ShelfLoader<[MediaItem]>()
  let content: VideoContentService

  var body: some View {
    VStack(spacing: 0) {
      Color.clear.frame(height: 0)
        .task {
          await loader.load(label: "similar") { try await fetch() }
        }
      if let items = loader.value, !items.isEmpty {
        PosterShelf(title: "Shelf_Similar", items: items)
      }
    }
  }

  private func fetch() async throws -> [MediaItem] {
    let history = try await content.fetchHistory()
    var seen = Set<Int>()
    let watched = history.filter { seen.insert($0.item.id).inserted }.prefix(3).map(\.item.id)
    guard !watched.isEmpty else { return [] }

    // Each source title is independent: one failing call must not drop the others.
    let lists: [[MediaItem]] = await withTaskGroup(of: (Int, [MediaItem]).self) { group in
      for (index, id) in watched.enumerated() {
        group.addTask { (index, (try? await content.fetchSimilar(to: id)) ?? []) }
      }
      var collected = [[MediaItem]](repeating: [], count: watched.count)
      for await (index, items) in group { collected[index] = items }
      return collected
    }

    // Interleave the lists so every watched title is represented, hide titles already watched.
    let exclude = Set(history.map(\.item.id))
    var added = Set<Int>()
    var result: [MediaItem] = []
    for row in 0..<(lists.map(\.count).max() ?? 0) {
      for list in lists where row < list.count {
        let item = list[row]
        if !exclude.contains(item.id), added.insert(item.id).inserted { result.append(item) }
      }
    }
    return Array(result.prefix(20))
  }
}

// MARK: - Collections

struct CollectionsShelfView: View {
  @Environment(\.horizontalSizeClass) private var sizeClass

  @StateObject private var loader = ShelfLoader<[MediaCollection]>()
  let content: VideoContentService

  var body: some View {
    VStack(spacing: 0) {
      Color.clear.frame(height: 0)
        .task {
          await loader.load(label: "collections") {
            try await content.fetchCollections(title: nil, sort: .watchers, descending: true, page: nil).items
          }
        }
      if let collections = loader.value, !collections.isEmpty {
        VStack(alignment: .leading, spacing: 10) {
          NavigationLink(value: SearchRoutes.collections) {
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
                NavigationLink(value: SearchRoutes.collection(collection)) {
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

// MARK: - Genres

private struct GenreGroup: Identifiable, Hashable {
  let title: String
  let ids: [Int]
  var id: String { title }
}

struct GenresShelfView: View {

  @StateObject private var loader = ShelfLoader<[GenreGroup]>()
  let content: VideoContentService

  @ScaledMetric(relativeTo: .subheadline) private var rowHeight: CGFloat = 48

  private var rows: [GridItem] { [GridItem(.fixed(rowHeight), spacing: 10), GridItem(.fixed(rowHeight), spacing: 10)] }

  var body: some View {
    VStack(spacing: 0) {
      Color.clear.frame(height: 0)
        .task {
          await loader.load(label: "genres") { Self.group(try await content.fetchGenres()) }
        }
      if let groups = loader.value, !groups.isEmpty {
        VStack(alignment: .leading, spacing: 10) {
          ShelfHeader(title: "Shelf_Genres")
          ScrollView(.horizontal, showsIndicators: false) {
            LazyHGrid(rows: rows, spacing: 10) {
              ForEach(groups) { group in
                NavigationLink(value: SearchRoutes.genre(title: group.title, ids: group.ids)) {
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

  /// The same genre exists once per content type; show it once and query all of its ids.
  private static func group(_ genres: [DiscoverGenre]) -> [GenreGroup] {
    var order: [String] = []
    var ids: [String: [Int]] = [:]
    for genre in genres {
      let key = genre.title.trimmingCharacters(in: .whitespaces)
      if ids[key] == nil { order.append(key) }
      if !(ids[key] ?? []).contains(genre.id) { ids[key, default: []].append(genre.id) }
    }
    return order.map { GenreGroup(title: $0, ids: ids[$0] ?? []) }
  }
}
