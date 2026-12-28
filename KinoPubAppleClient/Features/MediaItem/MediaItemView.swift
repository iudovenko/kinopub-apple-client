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
  @State private var downloadRequest: DownloadRequest?
  /// Phone: the primary button has scrolled away, show the sticky resume bar.
  @State private var primaryHidden = false
  /// The page is scrolled down (during the push the button is briefly off screen too: no bar then).
  @State private var scrolledDown = false
  /// Phone: the backdrop has scrolled away; the navigation bar gets its backing and the title.
  @State private var pastBackdrop = false
  /// Opened to pick another episode: scroll to the episodes once loaded and highlight the up-next one.
  private let focusEpisodes: Bool
  @State private var episodesFocused = false
  /// iPad: room for the header (the facts card goes beside the details only when there is enough).
  @Environment(\.chromeMetrics) private var metrics
  @State private var headerWidth: CGFloat = 1000
  @State private var stageScroll = TitleStageScroll()

  init(focusEpisodes: Bool = false, model: @autoclosure @escaping () -> MediaItemModel) {
    self.focusEpisodes = focusEpisodes
    _itemModelHolder = State(wrappedValue: LazyModel(model))
  }

#if os(iOS)
  @Environment(\.horizontalSizeClass) private var sizeClass
  @Environment(\.verticalSizeClass) private var verticalSizeClass
#endif

  /// A phone on its side: little height, so the poster goes beside the details instead of above them.
  private var isPhoneLandscape: Bool {
#if os(iOS)
    verticalSizeClass == .compact
#else
    false
#endif
  }

  private var isRegular: Bool {
#if os(iOS)
    sizeClass == .regular
#else
    true
#endif
  }

  /// The same 20-pt margins as every other screen: the poster stands under the back button (as in the mockup).
  private var horizontalInset: CGFloat { metrics.titleInset }

  var body: some View {
    @Bindable var errorHandler = errorHandler
    Group {
      if itemModel.loadFailed {
        MessageStateView(systemImage: "xmark.icloud", title: "MediaItem_LoadFailed",
                         message: network.isOnline ? "MediaItem_LoadFailed_Server" : "Error_Offline",
                         primary: .init("Error_Retry", systemImage: "arrow.clockwise",
                                        identifier: "mediaItem.error.retry") { itemModel.fetchData() },
                         identifier: "mediaItem.error")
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
    .background {
      if metrics.showsTitleHero {
        TitleStage(item: itemModel.knownItem, scroll: stageScroll)
      } else {
        Color.KinoPub.background.ignoresSafeArea()
      }
    }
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
    ScrollViewReader { proxy in
    ScrollView(.vertical) {
      VStack(alignment: .leading, spacing: 0) {
        if metrics.showsTitleHero {
          // A TV: art across the whole screen with the title over it (docs/specs/tvos.md §1.4).
          MediaItemHeroSlot(model: itemModel, onPlayFromStart: { playFromStart($0) }, onFocus: {
            // Back up from the episodes: the whole header, not just the button.
            withAnimation(.smooth(duration: 0.5)) { proxy.scrollTo(Self.headerAnchor, anchor: .top) }
          })
          .id(Self.headerAnchor)
          .task(id: itemModel.itemLoaded) { await itemModel.loadSchedule() }
        } else if isRegular {
          regularHeader
        } else {
          compactHeader
        }
        if itemModel.itemLoaded, itemModel.hasSeasons {
          MediaItemEpisodesShelf(model: itemModel,
                                 horizontalInset: horizontalInset,
                                 highlightUpNext: focusEpisodes,
                                 onPlayFromStart: { playFromStart($0) },
                                 onPlayRandom: { playRandom($0) },
                                 onDownload: { episode in
            downloadRequest = DownloadRequest(preselected: Set([itemModel.downloadable(for: episode)?.id].compactMap { $0 }))
          })
          .padding(.top, isRegular ? 32 : 28)
          .id(Self.episodesAnchor)
        }
        if !isRegular {
          MediaItemInfoCard(model: itemModel)
            .padding(.horizontal, horizontalInset)
            .padding(.top, 28)
        }
        if itemModel.itemLoaded, MediaItemPeopleSection.hasPeople(itemModel.mediaItem) {
          MediaItemPeopleSection(mediaItem: itemModel.mediaItem, collapsedCount: isRegular ? 5 : 4)
            .padding(.horizontal, horizontalInset)
            .padding(.top, 32)
        }
        if !itemModel.similar.isEmpty {
          PosterShelf(title: "Reco_Similar_Title", items: itemModel.similar, inset: horizontalInset,
                      postersOnly: true) { AppRoute.details($0) }
            .padding(.top, 28)
        }
      }
      .padding(.bottom, 32)
      .frame(maxWidth: metrics.titleMaxWidth)
      .frame(maxWidth: .infinity)
      .background(alignment: .top) {
        if isRegular, !metrics.showsTitleHero {
          MediaItemAmbientBackdrop(mediaItem: itemModel.mediaItem, height: 560)
            .padding(.top, -200)
        }
      }
    }
    .onScrollGeometryChange(for: Double.self) { geometry in
      min(max((geometry.contentOffset.y + geometry.contentInsets.top) / 600, 0), 1)
    } action: { _, progress in
      stageScroll.progress = progress
    }
    .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > 120 } action: { _, down in
      scrolledDown = down
    }
    .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > 230 } action: { _, past in
      pastBackdrop = past
    }
    // Phone upright: the backdrop starts at the very top, under the status bar and the back button.
    // A TV: the header's art runs to every edge (under the tabs and the overscan margin).
    .ignoresSafeArea(.container, edges: metrics.fullBleedFeed ? .all : (isPhonePortrait ? .top : []))
    .task(id: itemModel.itemLoaded) { await focusEpisodesIfNeeded(proxy) }
    }
    .safeAreaInset(edge: .bottom) { resumeBarSlot }
#if os(iOS)
    // Phone: once the backdrop is gone, a backed bar with the title, so «Назад» never floats over the text.
    .modifier(PhoneTitleBar(enabled: isPhonePortrait, title: itemModel.mediaItem.localizedTitle, showsTitle: pastBackdrop))
    .animation(.easeInOut(duration: 0.2), value: pastBackdrop)
#endif
  }

  /// The resume bar's room is there from the start, and only the bar comes and goes in it: an inset that grew while
  /// the page was still moving shifted its end, and a fast scroll to the bottom twitched.
  @ViewBuilder
  private var resumeBarSlot: some View {
    if !isRegular, itemModel.itemLoaded, let target = itemModel.playbackTarget {
      let isShown = primaryHidden && scrolledDown
      ZStack(alignment: .bottom) {
        Color.clear
          .frame(height: MediaItemResumeBar.height)
          .allowsHitTesting(false)
          .accessibilityHidden(true)
        if isShown {
          MediaItemResumeBar(mediaItem: itemModel.mediaItem, target: target)
            .motionTransition(.move(edge: .bottom).combined(with: .opacity))
        }
      }
      .animation(.snappy, value: isShown)
    }
  }

  private var isPhonePortrait: Bool { !isRegular && !isPhoneLandscape }

  private static let episodesAnchor = "mediaItem.episodes"
  private static let headerAnchor = "mediaItem.header"

  /// «Choose another episode»: once the episodes are on the page, bring their header up under the navigation bar
  /// (the season shown is the up-next one; on a phone its shelf already starts at that card).
  private func focusEpisodesIfNeeded(_ proxy: ScrollViewProxy) async {
    guard focusEpisodes, !episodesFocused, itemModel.itemLoaded, itemModel.hasSeasons else { return }
    episodesFocused = true
    // Let the shelf lay out first.
    try? await Task.sleep(for: .milliseconds(350))
    // The episode to continue, in the middle of the screen (the rows of a phone no longer start at it).
    withAnimation(.snappy) {
      if let next = itemModel.upNext { proxy.scrollTo(next.id, anchor: .center) } else { proxy.scrollTo(Self.episodesAnchor, anchor: .top) }
    }
  }

  // MARK: - Headers

  /// iPad / large windows: a small poster, the details beside it and the facts card at the right, over the dimmed
  /// frame of the title; when the facts do not fit beside the details they go under them.
  var regularHeader: some View {
    // Poster 140 + details (at least 370) + facts 260 and the gaps: beside each other from about 820 points.
    let wide = headerWidth >= 820
    let layout = wide ? AnyLayout(HStackLayout(alignment: .top, spacing: 24))
                      : AnyLayout(VStackLayout(alignment: .leading, spacing: 24))
    return layout {
      HStack(alignment: .top, spacing: 24) {
        regularPoster
        details
      }
      MediaItemInfoCard(model: itemModel)
        .frame(width: wide ? 284 : nil)
        .frame(maxWidth: wide ? nil : 640, alignment: .leading)
    }
    .padding(.horizontal, horizontalInset)
    .padding(.top, 12)
    .onGeometryChange(for: CGFloat.self) { $0.size.width - 2 * horizontalInset } action: { headerWidth = $0 }
  }

  private var regularPoster: some View {
    MediaItemPosterView(mediaItem: itemModel.mediaItem, isSkeleton: !itemModel.itemLoaded, cornerRadius: 12)
      .frame(width: 140)
  }

  /// Phone: wide backdrop when the item has one, otherwise the poster; details underneath.
  @ViewBuilder
  var compactHeader: some View {
    if isPhoneLandscape {
      HStack(alignment: .top, spacing: 20) {
        MediaItemPosterView(mediaItem: itemModel.mediaItem, isSkeleton: !itemModel.itemLoaded)
          .frame(width: 150)
        details
      }
      .padding(.horizontal, horizontalInset)
      .padding(.top, 8)
    } else {
      VStack(alignment: .leading, spacing: 16) {
      if MediaItemBackdropView.hasWideImage(itemModel.mediaItem) {
        MediaItemBackdropView(mediaItem: itemModel.mediaItem, height: 290)
      } else {
        MediaItemPosterView(mediaItem: itemModel.mediaItem, isSkeleton: !itemModel.itemLoaded)
          .frame(maxWidth: 220)
          .frame(maxWidth: .infinity)
          // Under the status bar and the back button (the page starts at the screen's top edge).
          .padding(.top, 100)
      }
      details
        .padding(.horizontal, horizontalInset)
      }
    }
  }

  var details: some View {
    MediaItemDescriptionCard(model: itemModel,
                             onDownload: { downloadRequest = DownloadRequest() },
                             onPlayFromStart: { playFromStart($0) },
                             onPrimaryVisible: { primaryHidden = !$0 },
                             layout: isRegular ? .regular : .compact)
      .frame(maxWidth: .infinity, alignment: .leading)
  }

  /// «Смотреть с начала»: clears the saved position, then opens the player (which then does not offer to continue).
  private func playFromStart(_ item: any PlayableItem) {
    Task {
      await itemModel.resetPosition(of: item, using: appContext.actionsService)
      navigationState.player = PlayerPresentation(item: item, watchMode: .media, start: .startOver)
    }
  }

  /// «Случайная серия»: plays from 0:00 and offers the episode's saved position, which it keeps (it used to be
  /// cleared first); the player keeps picking random episodes.
  private func playRandom(_ item: any PlayableItem) {
    guard navigationState.player == nil else { return }
    navigationState.player = PlayerPresentation(item: item, watchMode: .media, shuffle: true, start: .beginning)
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

#if os(iOS)
/// Phone upright: an inline title and a backed bar once the backdrop has scrolled away; nothing changes elsewhere.
private struct PhoneTitleBar: ViewModifier {
  let enabled: Bool
  let title: String
  let showsTitle: Bool

  func body(content: Content) -> some View {
    if enabled {
      content
        .navigationTitle(showsTitle ? title : "")
        .inlineNavigationTitle()
        .toolbarBackgroundVisibility(showsTitle ? .visible : .hidden, for: .navigationBar)
        // iOS 26 bars are clear glass: once it is backed, an opaque dark fill keeps the episodes from showing through.
        .toolbarBackground(Color.KinoPub.background.opacity(0.92), for: .navigationBar)
    } else {
      content
    }
  }
}
#endif

#Preview {
  NavigationStack {
    MediaItemView(model: MediaItemModel(mediaItemId: MediaItem.mock().id,
                                        itemsService: VideoContentServiceMock(),
                                        downloadManager: DownloadManager<DownloadMeta>(fileSaver: FileSaver(),
                                                                                    database: DownloadedFilesDatabase<DownloadMeta>(fileSaver: FileSaver())),
                                        errorHandler: ErrorHandler()))
  }
}
