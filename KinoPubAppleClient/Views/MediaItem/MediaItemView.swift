//
//  MediaItemView.swift
//  KinoPubAppleClient
//
//  Created by Kirill Kunst on 28.07.2023.
//

import Foundation
import SwiftUI
import KinoPubUI
import KinoPubBackend
import KinoPubKit

struct MediaItemView: View {
  
  @EnvironmentObject var errorHandler: ErrorHandler
  @EnvironmentObject var network: NetworkMonitor
  @Environment(\.appContext) private var appContext
  @StateObject private var itemModel: MediaItemModel
  
  init(model: @autoclosure @escaping () -> MediaItemModel) {
    _itemModel = StateObject(wrappedValue: model())
  }
  
#if os(iOS)
  @Environment(\.horizontalSizeClass) private var sizeClass
#endif
  
  var toolbarItemPlacement: ToolbarItemPlacement {
#if os(iOS)
    .topBarTrailing
#elseif os(macOS)
    .navigation
#endif
  }
  
  var body: some View {
    Group {
      if itemModel.loadFailed {
        ErrorStateView(message: network.isOnline ? "Error_Server" : "Error_Offline") { itemModel.fetchData() }
          .onReceive(NotificationCenter.default.publisher(for: .networkRestored)) { _ in itemModel.fetchData() }
      } else {
        content
      }
    }
    .background(Color.KinoPub.background)
    #if os(iOS)
    // Keep the tab bar / sidebar toggle on iPad (regular width); hide it only where it would eat the phone screen.
    .toolbar(sizeClass == .compact ? .hidden : .automatic, for: .tabBar)
    #endif
    .toolbar {
      if itemModel.itemLoaded, let url = URL(string: "https://kino.pub/item/view/\(itemModel.mediaItemId)") {
        ToolbarItem(placement: toolbarItemPlacement) {
          ShareLink(item: url)
        }
      }
    }
    .task {
      itemModel.fetchData()
    }
    .handleError(state: $errorHandler.state)
  }

  var content: some View {
    ScrollView(.vertical) {
      #if os(iOS)
      let isRegular = sizeClass == .regular
      #else
      let isRegular = true
      #endif
      Group {
        if isRegular {
          // iPad / large windows: poster + actions on the left, details on the right.
          HStack(alignment: .top, spacing: 40) {
            headerView
            detailsColumn
          }
        } else {
          VStack(spacing: 24) {
            headerView
            detailsColumn
          }
        }
      }
      .padding(24)
      .frame(maxWidth: 1200)
      .frame(maxWidth: .infinity)
    }
  }

  var detailsColumn: some View {
    VStack(alignment: .leading, spacing: 28) {
      MediaItemDescriptionCard(mediaItem: itemModel.mediaItem,
                               isSkeleton: !itemModel.itemLoaded,
                               onDownload: { itemModel.startDownloads($0, selection: $1) },
                               inspectDownload: { try await itemModel.inspectDownload($0) },
                               isDownloaded: { itemModel.isDownloaded($0) },
                               isWatched: itemModel.isWatched,
                               onWatchedToggle: { itemModel.toggleWatched(using: appContext.actionsService) })
      MediaItemFieldsCard(mediaItem: itemModel.mediaItem, isSkeleton: !itemModel.itemLoaded)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }

  var headerView: some View {
    MediaItemHeaderView(size: .standard,
                        mediaItem: itemModel.mediaItem,
                        linkProvider: itemModel.linkProvider,
                        isSkeleton: !itemModel.itemLoaded)
  }
}

struct MediaItemView_Previews: PreviewProvider {
  struct Preview: View {
    var body: some View {
      MediaItemView(model: MediaItemModel(mediaItemId: MediaItem.mock().id,
                                          itemsService: VideoContentServiceMock(),
                                          downloadManager: DownloadManager<DownloadMeta>(fileSaver: FileSaver(),
                                                                                      database: DownloadedFilesDatabase<DownloadMeta>(fileSaver: FileSaver())),
                                          linkProvider: MainRoutesLinkProvider(),
                                          errorHandler: ErrorHandler()))
    }
  }
  static var previews: some View {
    NavigationStack {
      Preview()
    }
  }
}
