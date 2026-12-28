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
  @Environment(\.chromeMetrics) private var metrics
  @Environment(NavigationState.self) var navigationState: NavigationState
  @Environment(ErrorHandler.self) var errorHandler: ErrorHandler
  @Environment(\.appContext) var appContext
  @Environment(NetworkMonitor.self) private var network
  @Environment(AuthState.self) private var authState
  @Environment(\.horizontalSizeClass) private var sizeClass
  /// What the hero shows (a TV): the page behind it takes the colours.
  @State private var heroArtURL: URL?
  @State private var pageFocus = PageFocus()

  /// Bumped on pull-to-refresh so every shelf reloads.
  @State private var reloadToken = 0
  @State private var continueModel = ContinueWatchingModel()
  @State private var newEpisodesModel = NewEpisodesModel()
  /// Where the feed is scrolled, for the haze. Only `MainHaze` reads it, so scrolling redraws the haze, not Home.
  @State private var hazeScroll = MainHazeScroll()
  /// A pull-to-refresh that could not reach the server: a short capsule says so.
  @State private var refreshFailed = false
  /// A pull to refresh is running. The iPad hides the navigation bar on Home and the system spinner does not show
  /// there, so Home draws its own under the tab bar.
  @State private var isRefreshing = false

  /// «Не удалось обновить» after a pull that could not reach the server; what was shown stays.
  private var refreshFailedCapsule: some View {
    Label("Home_RefreshFailed", systemImage: "exclamationmark.arrow.trianglehead.2.clockwise.rotate.90")
      .font(.subheadline.weight(.semibold))
      .foregroundStyle(Color.KinoPub.text)
      .padding(.horizontal, 16)
      .padding(.vertical, 10)
      .glassEffect(.regular, in: Capsule())
      .accessibilityElement(children: .combine)
      .accessibilityIdentifier("main.refresh.failed")
  }

  /// The designer's offline state: a glass banner under the title (what loaded before stays) with a way to Downloads.
  private var offlineBanner: some View {
    HStack(spacing: 12) {
      Image(systemName: "wifi.slash")
        .foregroundStyle(Color.KinoPub.subtitle)
        .accessibilityHidden(true)
      Text("\(Text("Home_Offline_Title").fontWeight(.semibold)) \(Text("Home_Offline_Hint").foregroundStyle(Color.KinoPub.subtitle))")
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
        // Not lazy: a banner or a shelf made anew on the way back up starts from its first page and its skeleton, and the
        // feed jumps. There are only a few shelves, and their rows are lazy.
        VStack(alignment: .leading, spacing: metrics.shelfSpacing) {  // the mockup's tighter rhythm between shelves
          if metrics.showsHomeHero { MainHeroView(continueModel: continueModel, artURL: $heroArtURL) }
          if !network.isOnline {
            offlineBanner
              .padding(.horizontal, screenInset)
              .padding(.top, metrics.showsArtHeaders ? 8 : 0)
          }
          shelves
        }
        .padding(.vertical, metrics.screenVerticalInset)
        .padding(.bottom, metrics.showsArtHeaders ? 28 : 0)
      }
      .modifier(HomeArtBar())
      .environment(\.pageFocus, metrics.homeHoldsOwnTitles ? pageFocus : nil)
      .accessibilityIdentifier("main.feed")
      // Clamped: once the haze is off screen further scrolling changes nothing, so nothing is redrawn.
      .onScrollGeometryChange(for: MainHazeScroll.Position.self) { geometry in
        MainHazeScroll.Position(offset: min(max(geometry.contentOffset.y + geometry.contentInsets.top, 0), 600),
                                topInset: geometry.contentInsets.top)
      } action: { _, position in
        hazeScroll.position = position
      }
      // Behind the scroll view: moves up with the feed, stays put while it is pulled down.
      .background(alignment: .top) {
        if metrics.showsHomeHaze {
          MainHaze(first: continueModel.items.first, scroll: hazeScroll)
            // Up to the screen's edge: under the status bar too, not a black strip above the feed.
            .ignoresSafeArea(edges: .top)
        } else if metrics.showsHomeHero {
          ArtBackdrop(url: heroArtURL)
        }
      }
      // A TV: shelves run to the screen's edge (under the overscan margin) and keep their own 80 pt inset.
      .fullBleedContent()
      .overlay(alignment: .top) {
        if refreshFailed {
          refreshFailedCapsule
            .padding(.top, 8)
            .motionTransition(.move(edge: .top).combined(with: .opacity))
        } else if isRefreshing, metrics.showsArtHeaders || sizeClass == .regular {
          ProgressView()
            .tint(Color.KinoPub.text)
            .frame(width: 36, height: 36)
            .glassEffect(.regular, in: Circle())
            .padding(.top, 8)
            .motionTransition(.scale.combined(with: .opacity))
            .accessibilityIdentifier("main.refreshing")
        }
      }
      .sensoryFeedback(.error, trigger: refreshFailed) { _, failed in failed }
      // Shelves that failed behind the sign-in screen (no session yet) load again once it is accepted.
      .onChange(of: authState.signInCount) { reloadToken += 1 }
      .refreshable {
        reloadToken += 1
        let token = reloadToken
        // Not awaited: the recommendations pipeline is slow, old shelves stay until the new ones are ready.
        let content = appContext.contentService
        Task { @MainActor in await RecommendationsStore.shared.refresh(content: content) }
        // The spinner stays until the personal shelves have reloaded (at most 8 s). The wait runs in its own task:
        // SwiftUI cancels the refresh action as soon as the bumped token re-renders Home, and a cancelled wait ended
        // at once, so the spinner vanished as if nothing had happened.
        await Task { @MainActor in
          withAnimation(.snappy) { isRefreshing = true }
          defer { withAnimation(.snappy) { isRefreshing = false } }
          let deadline = Date.now.addingTimeInterval(8)
          while continueModel.finishedRefresh < token || newEpisodesModel.finishedRefresh < token, Date.now < deadline {
            try? await Task.sleep(for: .milliseconds(150))
          }
          if continueModel.lastLoadFailed {
            withAnimation(.snappy) { refreshFailed = true }
            Task {
              try? await Task.sleep(for: .seconds(3))
              withAnimation(.snappy) { refreshFailed = false }
            }
          }
        }.value
      }
      .navigationTitle("Main")
      // iPad: no bar over the feed, «Продолжить» is the first line (as in the mockup); the phone keeps its big title.
      .hidesNavigationBar(sizeClass == .regular || metrics.showsArtHeaders)
      .background(Color.KinoPub.background)
      .appRouteDestinations(appContext: appContext, errorHandler: errorHandler,
                            home: HomeDestinationModels(continueModel: continueModel, newEpisodesModel: newEpisodesModel))
      .handleError(state: $errorHandler.state)
      .onChange(of: pageFocus.isOnHero) { _, isOnHero in if isOnHero { navigationState.isStarting = false } }
    }
    // Outside the stack, so the pushed «Все» screens get them too: Home's models and its ways to open a title.
    .environment(continueModel)
    .environment(newEpisodesModel)
  }

  /// Starts the episode (or movie) of a "Continue watching" card right away; the player resumes from the saved
  /// position. The backend is flaky, so loading the title is retried a few times (the card shows a spinner) before
  /// falling back to the title page, which would otherwise open as an empty skeleton.
  private func openContinue(_ item: ContinueItem) async {
    await navigationState.play(item, content: appContext.contentService)
  }
  
  private var shelves: some View {
    MainShelvesHeader(continueModel: continueModel,
                      newEpisodesModel: newEpisodesModel,
                      content: appContext.contentService,
                      actions: appContext.actionsService,
                      reloadToken: reloadToken,
                      onContinue: { item in await openContinue(item) })
  }
}

/// Home on an iPhone and an iPad: the banners start at the very top of the screen; once they have scrolled away, what
/// goes under the status bar blurs.
private struct HomeArtBar: ViewModifier {
  @Environment(\.chromeMetrics) private var metrics
  @Environment(\.pageGeometry) private var page
  @State private var isPastArt = false

  func body(content: Content) -> some View {
    if metrics.showsArtHeaders {
      let height = metrics.bannerHeight(on: page)
      content
        .ignoresSafeArea(.container, edges: .top)
        .clearTopEdge(true)
        .onScrollGeometryChange(for: Bool.self) {
          $0.contentOffset.y + $0.contentInsets.top > height * 0.75
        } action: { _, past in
          isPastArt = past
        }
        .overlay(alignment: .top) {
          TopBlur(reach: 10)
            .opacity(isPastArt ? 1 : 0)
            .animation(.easeInOut(duration: 0.2), value: isPastArt)
        }
    } else {
      content
    }
  }
}

#Preview {
  MainView()
    .environment(NavigationState())
}
