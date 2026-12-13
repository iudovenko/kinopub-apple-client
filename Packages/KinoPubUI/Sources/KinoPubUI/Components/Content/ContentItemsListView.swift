//
//  ContentItemsListView.swift
//
//
//  Created by Kirill Kunst on 24.07.2023.
//

import Foundation
import SwiftUI
import KinoPubBackend

public struct ContentItemsListView: View {

  @Binding public var items: [MediaItem]
  public var onLoadMoreContent: (MediaItem) -> Void
  public var onRefresh: @Sendable () async -> Void
  public var navigationLinkProvider: (MediaItem) -> any Hashable

#if os(iOS)
  @Environment(\.horizontalSizeClass) private var sizeClass
#endif
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize

  var useReducedThumbnailSize: Bool {
#if os(iOS)
    if sizeClass == .compact {
      return true
    }
#endif
    return dynamicTypeSize >= .xxxLarge
  }

  var cellSize: Double {
    useReducedThumbnailSize ? 130 : 170
  }

  var gridLayout: [GridItem] {
    [GridItem(.adaptive(minimum: cellSize), spacing: 16, alignment: .top)]
  }

  public init(items: Binding<[MediaItem]>,
              onLoadMoreContent: @escaping (MediaItem) -> Void,
              onRefresh: @escaping @Sendable () async -> Void,
              navigationLinkProvider: @escaping (MediaItem) -> any Hashable) {
    self._items = items
    self.onRefresh = onRefresh
    self.onLoadMoreContent = onLoadMoreContent
    self.navigationLinkProvider = navigationLinkProvider
  }

  public var body: some View {
    ScrollView {
      LazyVGrid(columns: gridLayout, spacing: 22, content: {
        ForEach(items, id: \.id) { item in
          NavigationLink(value: navigationLinkProvider(item)) {
            ContentItemView(mediaItem: item)
              .onAppear {
                onLoadMoreContent(item)
              }
          }
          .buttonStyle(.plain)
        }
      })
      .padding(.horizontal, 16)
      .padding(.vertical, 12)
    }
    .refreshable { await onRefresh() }
  }

}

struct ContentItemsListView_Previews: PreviewProvider {

  struct Preview: View {
    @State var items: [MediaItem] = MediaItem.skeletonMock()

    var body: some View {
      ContentItemsListView(items: $items, onLoadMoreContent: { _ in

      }, onRefresh: {

      }, navigationLinkProvider: { _ in
        return ""
      })
    }
  }

  static var previews: some View {
    NavigationStack {
      Preview()
    }
  }
}
