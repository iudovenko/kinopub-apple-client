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

/// A player push that does not go through the tab's route enum (context menu actions cannot hold a `NavigationLink`).
private struct PlayRequest: Hashable, Identifiable {
  let id = UUID()
  let item: any PlayableItem

  static func == (lhs: PlayRequest, rhs: PlayRequest) -> Bool { lhs.id == rhs.id }
  func hash(into hasher: inout Hasher) { hasher.combine(id) }
}

/// Download sheet presentation, optionally with episodes ticked in advance.
private struct DownloadRequest: Identifiable {
  let id = UUID()
  var preselected: Set<String> = []
}

/// Title page in the spirit of the Apple TV app: backdrop, poster, title + meta + primary "Watch / Resume" button,
/// round secondary actions, the episodes shelf for series and the information table.
struct MediaItemView: View {

  @Environment(ErrorHandler.self) var errorHandler: ErrorHandler
  @Environment(NetworkMonitor.self) var network: NetworkMonitor
  @Environment(NavigationState.self) private var navigationState: NavigationState
  @Environment(\.appContext) private var appContext
  @State private var itemModelHolder: LazyModel<MediaItemModel>
  private var itemModel: MediaItemModel { itemModelHolder.value }
  @State private var playRequest: PlayRequest?
  @State private var downloadRequest: DownloadRequest?

  init(model: @autoclosure @escaping () -> MediaItemModel) {
    _itemModelHolder = State(wrappedValue: LazyModel(model))
  }

#if os(iOS)
  @Environment(\.horizontalSizeClass) private var sizeClass
#endif

  private var isRegular: Bool {
#if os(iOS)
    sizeClass == .regular
#else
    true
#endif
  }

  private var horizontalInset: CGFloat { isRegular ? 40 : 20 }

  var body: some View {
    @Bindable var errorHandler = errorHandler
    Group {
      if itemModel.loadFailed {
        ErrorStateView(message: network.isOnline ? "Error_Server" : "Error_Offline") { itemModel.fetchData() }
          .onReceive(NotificationCenter.default.publisher(for: .networkRestored)) { _ in itemModel.fetchData() }
      } else {
        content
          .onReceive(NotificationCenter.default.publisher(for: .networkRestored)) { _ in
            // Folders failed to load while offline: retry once the connection is back.
            guard itemModel.itemLoaded, !itemModel.bookmarkFoldersLoaded else { return }
            Task { await itemModel.fetchBookmarkFolders() }
          }
      }
    }
    .background(Color.KinoPub.background)
    #if os(iOS)
    // Keep the tab bar / sidebar toggle on iPad (regular width); hide it only where it would eat the phone screen.
    .toolbar(sizeClass == .compact ? .hidden : .automatic, for: .tabBar)
    #endif
    .task {
      // Only the first appearance loads the item; coming back from a pushed screen keeps it (and the season picked).
      itemModel.loadIfNeeded()
    }
    // Back from a pushed screen or from the full screen player (a cover does not trigger `onAppear`).
    .onAppear { refreshAfterReturn() }
    .onChange(of: navigationState.playerDismissals) { refreshAfterReturn() }
    .navigationDestination(item: $playRequest) { request in
      PlayerView(manager: PlayerManager(playItem: request.item,
                                        watchMode: .media,
                                        downloadedFilesDatabase: appContext.downloadedFilesDatabase,
                                        actionsService: appContext.actionsService))
    }
    // One sheet for series (pick episodes) and movies: quality, audio tracks, subtitles.
    .sheet(item: $downloadRequest) { request in
      EpisodesDownloadSheet(mediaItem: itemModel.mediaItem,
                            items: itemModel.downloadables,
                            isDownloaded: { itemModel.downloadedIDs.contains($0.id) },
                            inspect: { try await itemModel.inspectDownload($0) },
                            onConfirm: { itemModel.startDownloads($0, selection: $1) },
                            preselected: request.preselected)
    }
    .handleError(state: $errorHandler.state)
  }

  var content: some View {
    ScrollView(.vertical) {
      VStack(alignment: .leading, spacing: 0) {
        if isRegular {
          regularHeader
        } else {
          compactHeader
        }
        if itemModel.itemLoaded, itemModel.hasSeasons {
          MediaItemEpisodesShelf(model: itemModel,
                                 horizontalInset: horizontalInset,
                                 onPlayFromStart: { playFromStart($0) },
                                 onDownload: { episode in
            downloadRequest = DownloadRequest(preselected: Set([itemModel.downloadable(for: episode)?.id].compactMap { $0 }))
          })
          .padding(.top, 36)
        }
        MediaItemFieldsCard(mediaItem: itemModel.mediaItem, isSkeleton: !itemModel.itemLoaded)
          .frame(maxWidth: 900, alignment: .leading)
          .padding(.horizontal, horizontalInset)
          .padding(.top, 36)
      }
      .padding(.bottom, 32)
      .frame(maxWidth: 1400)
      .frame(maxWidth: .infinity)
    }
  }

  // MARK: - Headers

  /// iPad / large windows: backdrop across the top, the poster overlapping it, details next to the poster.
  var regularHeader: some View {
    VStack(alignment: .leading, spacing: 0) {
      MediaItemBackdropView(mediaItem: itemModel.mediaItem, height: 340)
      HStack(alignment: .top, spacing: 36) {
        MediaItemPosterView(mediaItem: itemModel.mediaItem, isSkeleton: !itemModel.itemLoaded)
          .frame(width: 240)
          // Lifts the poster into the backdrop without moving the text column.
          .padding(.top, -150)
        details
      }
      .padding(.horizontal, horizontalInset)
      .padding(.top, 8)
    }
  }

  /// Phone: wide backdrop when the item has one, otherwise the poster; details underneath.
  var compactHeader: some View {
    VStack(alignment: .leading, spacing: 16) {
      if MediaItemBackdropView.hasWideImage(itemModel.mediaItem) {
        MediaItemBackdropView(mediaItem: itemModel.mediaItem, height: 240)
      } else {
        MediaItemPosterView(mediaItem: itemModel.mediaItem, isSkeleton: !itemModel.itemLoaded)
          .frame(maxWidth: 220)
          .frame(maxWidth: .infinity)
          .padding(.top, 8)
      }
      details
        .padding(.horizontal, horizontalInset)
    }
  }

  var details: some View {
    MediaItemDescriptionCard(model: itemModel,
                             onDownload: { downloadRequest = DownloadRequest() },
                             onPlayFromStart: { playFromStart($0) })
      .frame(maxWidth: .infinity, alignment: .leading)
  }

  /// Clears the saved position, then opens the player (which then does not offer to continue).
  private func playFromStart(_ item: any PlayableItem) {
    Task {
      await itemModel.resetPosition(of: item, using: appContext.actionsService)
#if os(iOS)
      navigationState.player = PlayerPresentation(item: item, watchMode: .media)
#else
      playRequest = PlayRequest(item: item)
#endif
    }
  }

  /// Positions / watched marks / downloads may have changed while another screen or the player was on top.
  private func refreshAfterReturn() {
    guard itemModel.itemLoaded else { return }
    itemModel.refreshDownloaded()
    Task {
      await itemModel.refreshWatchState(using: appContext.actionsService)
      // The player stores its final position without waiting: read the marks once more a moment later.
      try? await Task.sleep(for: .seconds(2))
      await itemModel.refreshWatchState(using: appContext.actionsService)
    }
  }
}

struct MediaItemView_Previews: PreviewProvider {
  struct Preview: View {
    var body: some View {
      MediaItemView(model: MediaItemModel(mediaItemId: MediaItem.mock().id,
                                          itemsService: VideoContentServiceMock(),
                                          downloadManager: DownloadManager<DownloadMeta>(fileSaver: FileSaver(),
                                                                                      database: DownloadedFilesDatabase<DownloadMeta>(fileSaver: FileSaver())),
                                          errorHandler: ErrorHandler()))
    }
  }
  static var previews: some View {
    NavigationStack {
      Preview()
    }
  }
}
