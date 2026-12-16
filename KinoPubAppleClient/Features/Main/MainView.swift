//
//  MainView.swift
//  KinoPubAppleClient
//
//  Created by Kirill Kunst on 22.07.2023.
//
import SwiftUI
import KinoPubUI
import KinoPubBackend

struct MainView: View {
  @Environment(\.screenInset) private var screenInset
  @Environment(NavigationState.self) var navigationState: NavigationState
  @Environment(ErrorHandler.self) var errorHandler: ErrorHandler
  @Environment(\.appContext) var appContext
  @Environment(NetworkMonitor.self) private var network
  @Environment(\.horizontalSizeClass) private var sizeClass

  /// Bumped on pull-to-refresh so every shelf reloads.
  @State private var reloadToken = 0
  @State private var continueModel = ContinueWatchingModel()
  @State private var newEpisodesModel = NewEpisodesModel()

  var toolbarItemPlacement: ToolbarItemPlacement {
#if os(iOS)
    .topBarTrailing
#elseif os(macOS)
    .navigation
#endif
  }

  /// The designer's offline state: a glass banner under the title (what loaded before stays) with a way to Downloads.
  private var offlineBanner: some View {
    HStack(spacing: 12) {
      Image(systemName: "wifi.slash")
        .foregroundStyle(Color.KinoPub.subtitle)
        .accessibilityHidden(true)
      (Text("Home_Offline_Title").fontWeight(.semibold) + Text(verbatim: " ") + Text("Home_Offline_Hint").foregroundStyle(Color.KinoPub.subtitle))
        .font(.subheadline)
        .foregroundStyle(Color.KinoPub.text)
        .frame(maxWidth: .infinity, alignment: .leading)
      Button { navigationState.openDownloads() } label: {
        Label("Home_Offline_Downloads", systemImage: "arrow.down.to.line")
          .font(.subheadline.weight(.semibold))
      }
      .buttonStyle(.glass)
      .tint(Color.KinoPub.text)
      .accessibilityIdentifier("main.offline.downloads")
    }
    .padding(.leading, 16)
    .padding(.trailing, 8)
    .padding(.vertical, 8)
    .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("main.offline")
  }

  /// Home holds the personal shelves and what is on now; the catalog of every kind is on Discover.
  var body: some View {
    @Bindable var errorHandler = errorHandler
    @Bindable var navigationState = navigationState
    NavigationStack(path: $navigationState.mainRoutes) {
      ScrollView {
        LazyVStack(alignment: .leading, spacing: 8) {  // the mockup's tighter rhythm between shelves
          if !network.isOnline {
            offlineBanner
              .padding(.horizontal, screenInset)
          }
          shelves
        }
        .padding(.vertical, 8)
      }
      .accessibilityIdentifier("main.feed")
      .refreshable {
        reloadToken += 1
        // Not awaited: the recommendations pipeline is slow, old shelves stay until the new ones are ready.
        let content = appContext.contentService
        Task { @MainActor in await RecommendationsStore.shared.refresh(content: content) }
      }
      .navigationTitle("Main")
      // iPad: no bar over the feed, «Продолжить» is the first line (as in the mockup); the phone keeps its big title.
      .toolbar(sizeClass == .regular ? .hidden : .automatic, for: .navigationBar)
      .background(Color.KinoPub.background)
      .appRouteDestinations(appContext: appContext, errorHandler: errorHandler)
      .standardPosterContextActions(contentService: appContext.contentService) { item in
        navigationState.mainRoutes.append(.details(item))
      }
      .handleError(state: $errorHandler.state)
    }
    // Outside the stack, so the pushed «Все» screens get them too: Home's models and its ways to open a title.
    .environment(continueModel)
    .environment(newEpisodesModel)
    .environment(\.continueOpen, { item in await openContinue(item) })
    .environment(\.continueChooseEpisode, { item in navigationState.mainRoutes.append(.episodes(item.id)) })
  }

  /// Starts the episode (or movie) of a "Continue watching" card right away; the player resumes from the saved
  /// position. The backend is flaky, so loading the title is retried a few times (the card shows a spinner) before
  /// falling back to the title page, which would otherwise open as an empty skeleton.
  private func openContinue(_ item: ContinueItem) async {
    guard navigationState.player == nil else { return }
    var loaded: MediaItem?
    for attempt in 1...2 where loaded == nil {
      loaded = await ContinueDetailsCache.shared.details(for: item.id, content: appContext.contentService)
      if loaded == nil, attempt < 2 { try? await Task.sleep(for: .seconds(1)) }
      if Task.isCancelled { return }
    }
    guard let loaded else {
      navigationState.mainRoutes.append(.detailsById(item.id))
      return
    }
    if let key = item.episode {
      guard let episode = ContinueTarget.episode(in: loaded, key: key) else {
        navigationState.mainRoutes.append(.details(loaded))
        return
      }
      navigationState.player = PlayerPresentation(item: episode, watchMode: .media)
    } else {
      navigationState.player = PlayerPresentation(item: loaded, watchMode: .media)
    }
  }
  
  private var shelves: some View {
    MainShelvesHeader(continueModel: continueModel,
                      newEpisodesModel: newEpisodesModel,
                      content: appContext.contentService,
                      actions: appContext.actionsService,
                      reloadToken: reloadToken,
                      onContinue: { item in await openContinue(item) },
                      onChooseEpisode: { item in navigationState.mainRoutes.append(.episodes(item.id)) })
  }
}

struct MainView_Previews: PreviewProvider {
  static let navState = NavigationState()
  
  static var previews: some View {
    MainView()
      .environment(navState)
  }
}
