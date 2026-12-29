//
//  HeroParts.swift
//  KinoPubAppleClient
//
//  What a TV's full-screen banners share: Home's hero and the banners of «Обзор» (docs/specs/tvos-1.3.md §3, §6).
//  Built on every platform, used where `ChromeMetrics.showsHomeHero` / `discoverSplitsKinds` are on.
//

import SwiftUI
import KinoPubUI

/// How full-screen art gives way to the page: a shade under the text on the left, and the art itself dissolving at
/// the bottom into whatever is behind it (the page's `FocusedArt`), not into black.
struct HeroArtFades: ViewModifier {
  /// How far the art reaches up under the tab bar (`HeroPager`'s `rise`).
  var rise: CGFloat = 0
  /// The shade under the tab bar (`UnderTabsShade`): Обзор's banners, whose kinds lie on the art there. Home's hero
  /// goes without it, as before 1.3's polish pass (the owner's call: the dark band under the bar looked wrong).
  var shadesUnderTabs = true

  func body(content: Content) -> some View {
    content
      .modifier(UnderTabsShade(rise: rise, isOn: shadesUnderTabs))
      .overlay {
        LinearGradient(stops: [.init(color: .black.opacity(0.92), location: 0), .init(color: .black.opacity(0.55), location: 0.35),
                               .init(color: .clear, location: 0.7)],
                       startPoint: .leading, endPoint: .trailing)
      }
      .mask {
        LinearGradient(stops: [.init(color: .black, location: 0.3), .init(color: .clear, location: 1)],
                       startPoint: .top, endPoint: .bottom)
      }
  }
}

/// A shade along the top of full-screen art, under the tab bar (`ChromeMetrics.artTopShadeHeight`): bright art (big
/// letters of a poster) stuck out around the bar's glass. Nothing where the height is 0.
struct UnderTabsShade: ViewModifier {
  /// The TV tab bar's bottom edge from the screen's top, for art that starts at the screen's top (the title page).
  static let tabBarBand: CGFloat = 120
  /// The art's top is this far above the page's (a banner reaching up under the tab bar): the shade is full over it.
  var rise: CGFloat = 0
  var isOn = true
  @Environment(\.chromeMetrics) private var metrics

  func body(content: Content) -> some View {
    content.overlay(alignment: .top) {
      if isOn, metrics.artTopShadeHeight > 0 {
        let height = rise + metrics.artTopShadeHeight
        let full = rise / height
        LinearGradient(stops: [.init(color: .black.opacity(0.92), location: 0), .init(color: .black.opacity(0.92), location: full),
                               .init(color: .black.opacity(0.4), location: full + (1 - full) * 0.5),
                               .init(color: .clear, location: 1)],
                       startPoint: .top, endPoint: .bottom)
          .frame(height: height)
          .allowsHitTesting(false)
      }
    }
  }
}

/// The pages of a hero under its buttons, the shown one as a longer dash. For VoiceOver and the UI tests one element,
/// `main.hero.page`, whose value is «2 из 8».
struct HeroPageDots: View {
  let count: Int
  let page: Int

  var body: some View {
    if count > 1 {
      HStack(spacing: 12) {
        ForEach(0..<count, id: \.self) { index in
          Capsule()
            .fill(.white.opacity(index == page ? 1 : 0.4))
            .frame(width: index == page ? 28 : 10, height: 10)
        }
      }
      .accessibilityElement()
      .accessibilityValue(Text("Hero_PageOf \(page + 1) \(count)"))
      .accessibilityIdentifier("main.hero.page")
    }
  }
}

/// A button of a banner: the main one or the second beside it.
struct HeroTarget<PageID: Hashable>: Hashable {
  let page: PageID
  var isSecond = false
}

/// Full-screen banners side by side, turned with the remote: moving right past a banner's last button turns the page
/// (in 0.4 s; at once with Reduce Motion). `banner` lays the text and the buttons over the art and gives each button
/// its `HeroTarget` with the binding. Pages off screen are hidden from VoiceOver.
struct HeroPager<Page: Identifiable, Banner: View>: View {
  let pages: [Page]
  /// Below the feed's top edge; the art goes `rise` higher, to the edge of the screen.
  let height: CGFloat
  let rise: CGFloat
  /// Room for controls lying on the art above the banner (Обзор's kinds): the banner's frame ends below them, or Up
  /// would not find them.
  var controlsRoom: CGFloat = 0
  /// Asks for the focus once, when the screen opens (Home; Обзор leaves it to the tab bar).
  var takesFocus = false
  /// The shade under the tab bar along the art's top (`HeroArtFades.shadesUnderTabs`).
  var shadesUnderTabs = true
  let artURL: (Page) -> URL?
  @ViewBuilder let banner: (Page, FocusState<HeroTarget<Page.ID>?>.Binding) -> Banner

  @Environment(\.pageFocus) private var pageFocus
  @Environment(\.focusedArt) private var focusedArt
  @Environment(\.screenInset) private var screenInset
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @FocusState private var focused: HeroTarget<Page.ID>?
  @State private var current: Page.ID?
  @State private var didTakeFocus = false
  private var tookFocus: Bool { didTakeFocus || pageFocus?.heroTookFocus == true }

  private var shown: Page.ID? { current ?? pages.first?.id }

  var body: some View {
    ScrollView(.horizontal) {
      // Not lazy: the remote only reaches a banner that exists, and there are few.
      HStack(spacing: 0) {
        ForEach(pages) { page in
          ZStack(alignment: .bottom) {
            art(page)
            banner(page, $focused)
              .buttonStyle(BannerButtonStyle())
              .frame(height: height - controlsRoom)
          }
          .containerRelativeFrame(.horizontal)
          .accessibilityHidden(page.id != shown)
        }
      }
      .scrollTargetLayout()
    }
    .scrollTargetBehavior(.paging)
    // A button is narrower than the page: the focus alone would scroll only as far as the button.
    .scrollPosition(id: $current)
    .scrollIndicators(.never)
    .frame(height: height + rise)
    .padding(.top, -rise)
    // Under the buttons, at the screen's margin.
    .overlay(alignment: .bottomLeading) {
      HeroPageDots(count: pages.count, page: pages.firstIndex { $0.id == shown } ?? 0)
        .padding(.leading, screenInset)
        .padding(.bottom, 14)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: current)
    }
    // Only until the first banner had the focus: coming back from a page opened lower on Home, the focus returns
    // where it was (a «Все ›»), not up to the hero.
    .defaultFocus($focused, tookFocus ? nil : pages.first.map { HeroTarget(page: $0.id) })
    .focusGroup()
    .onDisappear { pageFocus?.isOnHero = false }
    .onChange(of: focused) { _, target in
      pageFocus?.isOnHero = target != nil
      guard let id = target?.page, let page = pages.first(where: { $0.id == id }) else { return }
      focusedArt?.show(artURL(page))
      guard id != shown else { return }
      if reduceMotion { current = id } else { withAnimation(.easeInOut(duration: 0.4)) { current = id } }
    }
    .onChange(of: pages.first?.id, initial: true) {
      // Before the focus reaches a banner the page already has the first one's colours.
      if focused != nil || focusedArt?.url == nil { focusedArt?.show(pages.first.flatMap(artURL)) }
    }
    .task {
      // The system starts in the tab bar; Home's first screen hands the focus to the first banner's main button once.
      // The tab bar may still be settling and refuse the first request: asks a few times, and stops once a banner
      // has the focus (where the user's own press would also have put it).
      guard takesFocus, !tookFocus else { return }
      didTakeFocus = true
      pageFocus?.heroTookFocus = true
      for _ in 0..<8 where focused == nil {
        try? await Task.sleep(for: .milliseconds(250))
        focused = pages.first.map { HeroTarget(page: $0.id) }
      }
    }
  }

  private func art(_ page: Page) -> some View {
    Color.clear
      .frame(height: height + rise)
      // What does not fit is cut at the bottom, under the fade: faces are at the top.
      .overlay(alignment: .top) {
        CachedImage(url: artURL(page)) { phase in
          if case .success(let image) = phase { image.resizable().scaledToFill() } else { Color.KinoPub.skeleton }
        }
      }
      .clipped()
      .modifier(HeroArtFades(rise: rise, shadesUnderTabs: shadesUnderTabs))
      .accessibilityHidden(true)
  }
}

/// No platter and no lift: the banner is the whole screen, and only its pill shows the focus.
struct BannerButtonStyle: ButtonStyle {
  func makeBody(configuration: ButtonStyleConfiguration) -> some View {
    configuration.label
      .opacity(configuration.isPressed ? 0.8 : 1)
  }
}

/// A banner's call to action, white while it has the focus.
struct BannerPill: View {
  let title: Text
  var systemImage: String?
  /// The press is being carried out.
  var isBusy = false
  @Environment(\.isFocused) private var isFocused

  var body: some View {
    HStack(spacing: 14) {
      if isBusy {
        ProgressView().controlSize(.small).tint(isFocused ? .black : .white)
      } else if let systemImage {
        Image(systemName: systemImage)
      }
      title.lineLimit(1)
    }
    .font(.system(size: 29, weight: .semibold))
    .foregroundStyle(isFocused ? Color.black : Color.white)
    .padding(.horizontal, 36)
    .frame(height: 66)
    .background(Color.white.opacity(isFocused ? 1 : 0.2), in: Capsule())
    .scaleEffect(isFocused ? 1.05 : 1)
    .animation(.easeOut(duration: 0.15), value: isFocused)
  }
}
