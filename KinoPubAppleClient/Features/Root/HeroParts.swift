//
//  HeroParts.swift
//  KinoPubAppleClient
//
//  What the full-screen heroes share: Home's, the title page's and the banners of «Обзор».
//

import SwiftUI
import KinoPubUI

/// How full-screen art gives way to the page: a shade under the text on the left, and the art itself dissolving at
/// the bottom into whatever is behind it (`ArtBackdrop`), not into black.
/// On an iPhone and an iPad the picture stays clearer: a little shade under the status bar, the text at the bottom.
struct HeroArtFades: ViewModifier {
  @Environment(\.chromeMetrics) private var metrics
  @Environment(\.pageGeometry) private var page

  func body(content: Content) -> some View {
    if metrics.isFocusDriven { wide(content) } else { tall(content) }
  }

  private func tall(_ content: Content) -> some View {
    content
      .overlay {
        LinearGradient(stops: [.init(color: .black.opacity(0.38), location: 0), .init(color: .clear, location: 0.2),
                               .init(color: .clear, location: 0.42), .init(color: .black.opacity(0.5), location: 1)],
                       startPoint: .top, endPoint: .bottom)
      }
      .overlay {
        if !metrics.heroIsCentered {
          LinearGradient(stops: [.init(color: .black.opacity(0.45), location: 0), .init(color: .clear, location: 0.6)],
                         startPoint: .leading, endPoint: .trailing)
        }
      }
      .mask {
        LinearGradient(stops: [.init(color: .black, location: 0.55), .init(color: .black.opacity(0.55), location: 0.78),
                               .init(color: .clear, location: 1)],
                       startPoint: .top, endPoint: .bottom)
      }
      // Beside a sidebar or a camera cutout the art ends before the screen does: no hard edge there.
      .mask {
        LinearGradient(stops: [.init(color: page.isCutLeading ? .clear : .black, location: 0), .init(color: .black, location: 0.08),
                               .init(color: .black, location: 0.92), .init(color: page.isCutTrailing ? .clear : .black, location: 1)],
                       startPoint: .leading, endPoint: .trailing)
      }
  }

  private func wide(_ content: Content) -> some View {
    content
      .overlay {
        LinearGradient(stops: [.init(color: .black.opacity(0.7), location: 0), .init(color: .black.opacity(0.35), location: 0.35),
                               .init(color: .clear, location: 0.65)],
                       startPoint: .leading, endPoint: .trailing)
      }
      .overlay {
        LinearGradient(stops: [.init(color: .clear, location: 0.4), .init(color: .black.opacity(0.5), location: 1)],
                       startPoint: .top, endPoint: .bottom)
      }
      .mask {
        LinearGradient(stops: [.init(color: .black, location: 0.62), .init(color: .clear, location: 1)],
                       startPoint: .top, endPoint: .bottom)
      }
  }
}

/// The pages of a hero under its buttons, the shown one as a longer dash.
struct HeroPageDots: View {
  let count: Int
  let page: Int
  @Environment(\.chromeMetrics) private var metrics

  var body: some View {
    let size = metrics.heroDotSize
    if count > 1 {
      HStack(spacing: metrics.isFocusDriven ? 12 : 7) {
        ForEach(0..<count, id: \.self) { index in
          Capsule()
            .fill(.white.opacity(index == page ? 1 : 0.4))
            .frame(width: index == page ? (size * 2.8).rounded() : size, height: size)
        }
      }
      .padding(.bottom, 8)
      .accessibilityHidden(true)
    }
  }
}

/// A button of a banner: the main one (the whole banner when it is the only one) or the second beside it.
struct HeroTarget<PageID: Hashable>: Hashable {
  let page: PageID
  var isSecond = false
}

/// Full-screen banners side by side, turned with the remote (moving past a banner's last button turns the page) or with
/// a finger: then the art slides a little slower than the text over it, and grows while the page is pulled down.
/// `banner` lays the text and the buttons over the art and gives each button its `HeroTarget` with the binding.
struct HeroPager<Page: Identifiable, Banner: View>: View {
  let pages: [Page]
  /// Below the feed's top edge; the art goes `rise` higher, to the edge of the screen.
  let height: CGFloat
  let rise: CGFloat
  /// Room for controls lying on the art: the focus frame ends below them, or Up would not find them.
  var controlsRoom: CGFloat = 0
  /// Asks for the focus once, when the screen opens.
  var takesFocus = false
  let art: (Page) -> PageArt?
  /// The page on screen changed.
  let onTurn: (Page) -> Void
  @ViewBuilder let banner: (Page, FocusState<HeroTarget<Page.ID>?>.Binding) -> Banner

  @Environment(\.pageFocus) private var pageFocus
  @Environment(\.chromeMetrics) private var metrics
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(NavigationState.self) private var navigationState
  @FocusState private var focused: HeroTarget<Page.ID>?
  @State private var current: Page.ID?
  @State private var didTakeFocus = false

  var body: some View {
    ScrollView(.horizontal) {
      Group {
        if metrics.isFocusDriven {
          // Not lazy: the remote only reaches a banner that exists, and there are few.
          HStack(spacing: 0) { banners }.scrollTargetLayout()
        } else {
          // Every frame is a dozen megabytes: only the ones near the screen.
          LazyHStack(spacing: 0) { banners }.scrollTargetLayout()
        }
      }
    }
    .scrollTargetBehavior(.paging)
    // The art pulled down grows over the top edge.
    .scrollClipDisabled(!metrics.isFocusDriven)
    // A button is narrower than the page: the focus alone would scroll only as far as the button.
    .scrollPosition(id: $current)
    .scrollIndicators(.never)
    .frame(height: height + rise)
    .padding(.top, -rise)
    .modifier(TouchPages(isEnabled: !metrics.isFocusDriven))
    .overlay(alignment: .bottom) {
      HeroPageDots(count: pages.count, page: pages.firstIndex { $0.id == current } ?? 0)
        .animation(.easeOut(duration: 0.2), value: current)
    }
    .focusGroup()
    .onDisappear { pageFocus?.isOnHero = false }
    .onChange(of: focused) { _, target in
      pageFocus?.isOnHero = target != nil
      guard let id = target?.page, let page = pages.first(where: { $0.id == id }), id != current else { return }
      withAnimation(.easeInOut(duration: 0.4)) { current = id }
      onTurn(page)
    }
    .onChange(of: current) { _, id in
      guard !metrics.isFocusDriven, let page = pages.first(where: { $0.id == id }) else { return }
      onTurn(page)
    }
    .sensoryFeedback(.selection, trigger: metrics.isFocusDriven ? nil : current)
    .task {
      // The sidebar may still be settling and refuse the first request: asks a few times, and stops once a banner
      // has the focus (where the user's own press would also have put it).
      guard takesFocus, !didTakeFocus else { return }
      didTakeFocus = true
      // The start screen goes as soon as the banner has its art.
      try? await Task.sleep(for: .milliseconds(400))
      navigationState.isStarting = false
      guard metrics.isFocusDriven else { return }
      for _ in 0..<40 where focused == nil {
        try? await Task.sleep(for: .milliseconds(100))
        focused = pages.first.map { HeroTarget(page: $0.id) }
      }
    }
  }

  private var banners: some View {
    ForEach(pages) { page in
      ZStack(alignment: .bottom) {
        if metrics.isFocusDriven { wideArt(page) } else { tallArt(page) }
        banner(page, $focused)
          .buttonStyle(BannerButtonStyle())
          .frame(height: height - controlsRoom)
      }
      .containerRelativeFrame(.horizontal)
    }
  }

  private func tallArt(_ page: Page) -> some View {
    let lag: CGFloat = reduceMotion ? 0 : 0.35
    return PageArtView(art: art(page), height: height + rise)
      .visualEffect { effect, proxy in
        effect.offset(x: -proxy.frame(in: .scrollView(axis: .horizontal)).minX * lag)
      }
      .clipShape(OpenTopRectangle())
  }

  private func wideArt(_ page: Page) -> some View {
    Color.clear
      .frame(height: height + rise)
      // What does not fit is cut at the bottom, under the fade: faces are at the top.
      .overlay(alignment: .top) {
        CachedImage(url: art(page)?.url) { phase in
          if case .success(let image) = phase { image.resizable().scaledToFill() } else { Color.KinoPub.skeleton }
        }
      }
      .clipped()
      .modifier(HeroArtFades())
      .accessibilityHidden(true)
  }
}

/// Cuts what sticks out at the sides, not what grows over the top.
private struct OpenTopRectangle: Shape {
  func path(in rect: CGRect) -> Path {
    Path(CGRect(x: rect.minX, y: rect.minY - 1200, width: rect.width, height: rect.height + 1200))
  }
}

private struct TouchPages: ViewModifier {
  let isEnabled: Bool

  func body(content: Content) -> some View {
    if isEnabled { content.clipShape(OpenTopRectangle()) } else { content }
  }
}

/// No platter and no lift: the banner is the whole screen, and only its pill shows the focus.
struct BannerButtonStyle: ButtonStyle {
  func makeBody(configuration: ButtonStyleConfiguration) -> some View {
    configuration.label
      .opacity(configuration.isPressed ? 0.8 : 1)
  }
}

/// A banner's call to action, white while the banner has the focus. Under a finger there is no focus: the main one is
/// always white, the second is glass.
struct BannerPill: View {
  let title: Text
  var systemImage: String?
  /// The press is being carried out.
  var isBusy = false
  /// Only the picture, on a circle.
  var isRound = false
  var isMain = true
  @Environment(\.isFocused) private var isFocused
  @Environment(\.chromeMetrics) private var metrics

  var body: some View {
    if metrics.isFocusDriven {
      label(isLit: isFocused)
        .background(Color.white.opacity(isFocused ? 1 : 0.2), in: Capsule())
        .scaleEffect(isFocused ? 1.05 : 1)
        .animation(.easeOut(duration: 0.15), value: isFocused)
    } else if isMain {
      label(isLit: true)
        .background(Color.white, in: Capsule())
        .contentShape(Capsule())
    } else {
      label(isLit: false)
        .glassEffect(.regular.interactive(), in: Capsule())
        .contentShape(Capsule())
    }
  }

  private func label(isLit: Bool) -> some View {
    HStack(spacing: metrics.isFocusDriven ? 14 : 9) {
      if isBusy {
        ProgressView().controlSize(.small).tint(isLit ? .black : .white)
      } else if let systemImage {
        Image(systemName: systemImage)
      }
      if !isRound { title.lineLimit(1).minimumScaleFactor(0.8) }
    }
    .font(.system(size: metrics.heroPillTextSize, weight: .semibold))
    .foregroundStyle(isLit ? Color.black : Color.white)
    .padding(.horizontal, isRound ? 0 : metrics.heroPillPadding)
    .frame(width: isRound ? metrics.heroPillHeight : nil, height: metrics.heroPillHeight)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(title)
  }
}
