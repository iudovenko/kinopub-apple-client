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
  @State private var showTonight = false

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
      Button { navigationState.selectedTab = .downloads } label: {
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
      .refreshable {
        reloadToken += 1
        // Not awaited: the recommendations pipeline is slow, old shelves stay until the new ones are ready.
        let content = appContext.contentService
        Task { @MainActor in await RecommendationsStore.shared.refresh(content: content) }
      }
      .navigationTitle("Main")
      // iPad: no bar over the feed; «Продолжить» is the first line with the dice on its right (as in the mockup).
      // The phone keeps its big title and the dice in the bar.
      .toolbar(sizeClass == .regular ? .hidden : .automatic, for: .navigationBar)
      .overlay(alignment: .topTrailing) {
        if sizeClass == .regular {
          tonightButton
            .buttonStyle(.glass)
            .buttonBorderShape(.circle)
            .labelStyle(.iconOnly)
            .padding(.trailing, screenInset)
            .padding(.top, 14)   // centred on the «Продолжить» row
        }
      }
      .toolbar {
        if sizeClass != .regular {
          ToolbarItem(placement: toolbarItemPlacement) { tonightButton }
        }
      }
      .sheet(isPresented: $showTonight) {
        TonightView(content: appContext.contentService)
          .presentationDetents([.large])
      }
      .background(Color.KinoPub.background)
      .appRouteDestinations(appContext: appContext, errorHandler: errorHandler)
      .standardPosterContextActions(contentService: appContext.contentService) { item in
        navigationState.mainRoutes.append(.details(item))
      }
      .handleError(state: $errorHandler.state)
    }
  }

  /// «What to watch tonight?»: a pick from the bookmarks.
  private var tonightButton: some View {
    Button { showTonight = true } label: {
      Label("Tonight_Card_Title", systemImage: "dice")
    }
    .accessibilityIdentifier("main.tonight")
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
    MainShelvesHeader(content: appContext.contentService,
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
