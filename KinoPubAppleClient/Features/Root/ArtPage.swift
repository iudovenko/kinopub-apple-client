//
//  ArtPage.swift
//  KinoPubAppleClient
//
//  Pages of an iPhone and an iPad, as in the Apple TV app (`ChromeMetrics.showsArtHeaders`): the page starts with a big
//  frame from the very top of the screen, under the status bar. It grows while the page is pulled down, lags behind a
//  little while it scrolls up, and dissolves into its own colours, which stay behind the whole page.
//

import SwiftUI
import KinoPubUI
import KinoPubBackend

/// The art of a page or a banner: a wide frame, or a portrait cover when there is no frame.
struct PageArt: Equatable {
  let url: URL
  var isPoster = false

  init?(_ string: String?, isPoster: Bool = false) {
    guard let string, !string.isEmpty, let url = URL(string: string) else { return nil }
    self.url = url
    self.isPoster = isPoster
  }

  init?(_ posters: Posters?) {
    guard let posters else { return nil }
    if let wide = PageArt(posters.wide) { self = wide } else if let big = PageArt(posters.big, isPoster: true) { self = big } else { return nil }
  }

  init?(_ item: MediaItem?) {
    guard let item, item.skeleton != true else { return nil }
    self.init(item.posters)
  }

  init?(_ collection: MediaCollection) {
    self.init(collection.artURL)
  }

  /// The best art among the first titles of a list: a real frame before a cover.
  static func first(of items: [MediaItem]) -> PageArt? {
    let arts = items.prefix(12).compactMap { PageArt($0) }
    return arts.first { !$0.isPoster } ?? arts.first
  }
}

extension MediaCollection {
  /// The biggest cover there is.
  var artURL: String? { posters?.big ?? posterURL }
}

/// The whole page with what lies under the bars, how much of it the bars take at the top, and whether something (a
/// sidebar, a camera on its side) takes a strip at the sides.
struct PageGeometry: Equatable {
  var size: CGSize = .zero
  var top: CGFloat = 0
  var isCutLeading = false
  var isCutTrailing = false
}

extension ChromeMetrics {
  /// Home's and Discover's banners, from the top of the screen on an iPhone and an iPad.
  func bannerHeight(on page: PageGeometry) -> CGFloat {
    showsArtHeaders ? artHeight(on: page.size) : homeHeroHeight
  }

  /// Lists of titles are walls of big cards over their own colours, not rows (everywhere but on a Mac).
  var showsWalls: Bool { libraryTitleSize != nil || showsArtHeaders }

  /// Between the lines of a wall of posters.
  var wallRowSpacing: CGFloat { posterGridRowSpacing ?? 22 }
}

extension EnvironmentValues {
  @Entry var pageGeometry = PageGeometry()
}

extension View {
  /// Tells everything inside how big the page is (`\.pageGeometry`).
  func measuresPage() -> some View { modifier(PageMeasure()) }

  /// Grows from its lower edge while the page is pulled down, so no gap opens above it; scrolls up slower than the page.
  func stretchesOnPull(height: CGFloat) -> some View { modifier(PullStretch(height: height)) }

  /// The bar over a page's art: nothing but its buttons at first; once the art is gone, a soft blur and the title.
  /// `title` nil: the bar's middle is taken by the page's own switch.
  func artBar(_ title: Text?, isBacked: Bool) -> some View { modifier(ArtBar(title: title, isBacked: isBacked)) }

  /// Pull to refresh. The system's spinner is hidden by the art, so such a page shows its own under the bar.
  func pageRefreshable(_ action: @escaping @MainActor () async -> Void) -> some View { modifier(PageRefresh(action: action)) }
}

private struct PageMeasure: ViewModifier {
  @Environment(\.pageGeometry) private var inherited
  @State private var measured: PageGeometry?

  func body(content: Content) -> some View {
    content
      .environment(\.pageGeometry, measured ?? inherited)
      .background {
        GeometryReader { proxy in
          let insets = proxy.safeAreaInsets
          Color.clear
            .onChange(of: PageGeometry(size: CGSize(width: proxy.size.width,
                                                    height: proxy.size.height + insets.top + insets.bottom),
                                       top: insets.top, isCutLeading: insets.leading > 0,
                                       isCutTrailing: insets.trailing > 0), initial: true) { _, new in
              // A keyboard is not a smaller page.
              guard new.size.width > 0, new.size.height > 0 else { return }
              measured = new
            }
        }
        .ignoresSafeArea(.keyboard)
      }
  }
}

private struct PullStretch: ViewModifier {
  let height: CGFloat
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  func body(content: Content) -> some View {
    let lag: CGFloat = reduceMotion ? 0 : 0.35
    content.visualEffect { effect, proxy in
      let top = proxy.frame(in: .scrollView(axis: .vertical)).minY
      return effect
        .scaleEffect(1 + max(top, 0) / max(height, 1), anchor: .bottom)
        .offset(y: max(-top, 0) * lag)
    }
  }
}

private struct ArtBar: ViewModifier {
  let title: Text?
  let isBacked: Bool
  @Environment(\.chromeMetrics) private var metrics

  func body(content: Content) -> some View {
    if metrics.showsArtHeaders {
      content
        .clearTopEdge(true)
        .overlay(alignment: .top) {
          TopBlur()
            .opacity(isBacked ? 1 : 0)
        }
        .navigationBarBackground(.hidden)
        .inlineNavigationTitle()
        .toolbar {
          if let title {
            ToolbarItem(placement: .principal) {
              title
                .font(.headline)
                .foregroundStyle(Color.KinoPub.text)
                .lineLimit(1)
                .opacity(isBacked ? 1 : 0)
                .accessibilityHidden(!isBacked)
            }
          }
        }
        .animation(.easeInOut(duration: 0.2), value: isBacked)
    } else {
      content
    }
  }
}

/// What scrolls under the bar blurs away towards the top edge, with no line under it.
struct TopBlur: View {
  /// Below the bars.
  var reach: CGFloat = 26

  var body: some View {
    GeometryReader { proxy in
      let height = proxy.safeAreaInsets.top + reach
      Rectangle()
        .fill(.ultraThinMaterial)
        .overlay(Color.black.opacity(0.25))
        .frame(height: height)
        .mask {
          LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.6), .init(color: .clear, location: 1)],
                         startPoint: .top, endPoint: .bottom)
        }
        .offset(y: -proxy.safeAreaInsets.top)
    }
    .allowsHitTesting(false)
    .accessibilityHidden(true)
  }
}

private struct PageRefresh: ViewModifier {
  let action: @MainActor () async -> Void
  @Environment(\.chromeMetrics) private var metrics
  @State private var isRefreshing = false

  func body(content: Content) -> some View {
    if metrics.showsArtHeaders {
      content
        .refreshable {
          // In a task of its own: SwiftUI cancels the refresh action as soon as the page is drawn anew.
          await Task { @MainActor in
            withAnimation(.snappy) { isRefreshing = true }
            await action()
            withAnimation(.snappy) { isRefreshing = false }
          }.value
        }
        .overlay(alignment: .top) {
          if isRefreshing {
            RefreshBadge()
              .padding(.top, 8)
              .motionTransition(.scale.combined(with: .opacity))
          }
        }
    } else {
      content.refreshable { await action() }
    }
  }
}

/// The spinner of a running refresh on a glass circle.
struct RefreshBadge: View {
  var body: some View {
    ProgressView()
      .tint(Color.KinoPub.text)
      .frame(width: 40, height: 40)
      .glassEffect(.regular, in: Circle())
      .accessibilityIdentifier("page.refreshing")
  }
}

/// The art itself at the top of a page, `height` tall; nil keeps the place with a quiet shine.
struct PageArtView: View {
  let art: PageArt?
  let height: CGFloat

  var body: some View {
    ZStack {
      LinearGradient(colors: [.white.opacity(0.12), .white.opacity(0.03)], startPoint: .top, endPoint: .bottom)
      HeroArt(url: art?.url, isPoster: art?.isPoster ?? false)
    }
    .frame(height: height)
    .frame(maxWidth: .infinity)
    .clipped()
    .modifier(HeroArtFades())
    .stretchesOnPull(height: height)
    .allowsHitTesting(false)
    .accessibilityHidden(true)
  }
}

/// A scrolled page under its art: `headline` lies at the bottom of the art, `content` follows it.
struct ArtScroll<Headline: View, Content: View>: View {
  /// In the bar once the headline has gone under it.
  let title: Text?
  let art: PageArt?
  /// Without the art the headline stands right under the bar (nothing found, a failed load).
  var showsArt = true
  /// Of a full-screen banner's height.
  var share: CGFloat = 0.62
  @ViewBuilder let headline: () -> Headline
  @ViewBuilder let content: () -> Content

  @Environment(\.chromeMetrics) private var metrics
  @Environment(\.screenInset) private var screenInset
  @Environment(\.pageGeometry) private var page
  @State private var isPastArt = false

  var body: some View {
    let height = metrics.artHeight(on: page.size, share: share)
    ScrollView {
      VStack(alignment: .leading, spacing: 0) {
        headline()
          .padding(.horizontal, screenInset)
          .padding(.top, page.top + (showsArt ? 60 : 12))
          .padding(.bottom, 18)
          .frame(maxWidth: .infinity, minHeight: showsArt ? height : 0, alignment: .bottomLeading)
          .background(alignment: .top) { if showsArt { PageArtView(art: art, height: height) } }
        content()
      }
      .padding(.bottom, 28)
    }
    .ignoresSafeArea(.container, edges: .top)
    .onScrollGeometryChange(for: Bool.self) {
      $0.contentOffset.y + $0.contentInsets.top > (showsArt ? height - page.top - 70 : 40)
    } action: { _, past in
      isPastArt = past
    }
    .artBar(title, isBacked: isPastArt)
    .background { if showsArt { ArtBackdrop(url: art?.url) } else { PageBackground() } }
  }
}

/// The big name of a page on its art with a quiet line under it.
struct PageHeadline: View {
  let title: Text
  var subtitle: Text?
  @Environment(\.chromeMetrics) private var metrics

  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      title
        .font(.system(size: metrics.pageTitleSize, weight: .heavy))
        .foregroundStyle(Color.KinoPub.text)
        .lineLimit(3)
        .minimumScaleFactor(0.6)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityAddTraits(.isHeader)
      if let subtitle {
        subtitle
          .font(.system(size: metrics.heroTextSize, weight: .medium))
          .foregroundStyle(.white.opacity(0.75))
          .lineLimit(1)
      }
    }
    .shadow(color: .black.opacity(0.35), radius: 12, y: 2)
  }
}
