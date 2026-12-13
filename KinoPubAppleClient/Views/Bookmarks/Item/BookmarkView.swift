//
//  BookmarkView.swift
//  KinoPubAppleClient
//
//  Created by Kirill Kunst on 6.08.2023.
//

import Foundation
import SwiftUI
import KinoPubUI
import KinoPubBackend

struct BookmarkView: View {
  @EnvironmentObject var navigationState: NavigationState
  @EnvironmentObject var errorHandler: ErrorHandler
  @EnvironmentObject var network: NetworkMonitor
  
  @StateObject private var model: BookmarkModel
  @Environment(\.appContext) var appContext

  init(model: @autoclosure @escaping () -> BookmarkModel) {
    _model = StateObject(wrappedValue: model())
  }

  var body: some View {
    Group {
      if model.loadFailed {
        ErrorStateView(message: network.isOnline ? "Error_Server" : "Error_Offline") { model.refresh() }
          .onReceive(NotificationCenter.default.publisher(for: .networkRestored)) { _ in model.refresh() }
      } else if model.isLoaded && model.items.isEmpty {
        emptyView
      } else {
        listView
      }
    }
    .navigationTitle(model.bookmark.title)
    .background(Color.KinoPub.background)
    .task {
      await model.fetchItems()
    }
    .handleError(state: $errorHandler.state)
  }

  var emptyView: some View {
    ContentUnavailableView("This folder is empty", systemImage: "folder")
  }

  var listView: some View {
    ContentItemsListView(items: $model.items, onLoadMoreContent: { _ in
    }, onRefresh: {
      await model.refresh()
    }, navigationLinkProvider: { item in
      BookmarksRoutesLinkProvider().link(for: item)
    })
  }
}
