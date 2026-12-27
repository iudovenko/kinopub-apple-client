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
struct HeroArtFades: ViewModifier {
  func body(content: Content) -> some View {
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

  var body: some View {
    if count > 1 {
      HStack(spacing: 12) {
        ForEach(0..<count, id: \.self) { index in
          Capsule()
            .fill(.white.opacity(index == page ? 1 : 0.4))
            .frame(width: index == page ? 28 : 10, height: 10)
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

/// Full-screen banners side by side, turned with the remote: moving past a banner's last button turns the page.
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
  let artURL: (Page) -> URL?
  /// The page on screen changed.
  let onTurn: (Page) -> Void
  @ViewBuilder let banner: (Page, FocusState<HeroTarget<Page.ID>?>.Binding) -> Banner

  @Environment(\.pageFocus) private var pageFocus
  @Environment(NavigationState.self) private var navigationState
  @FocusState private var focused: HeroTarget<Page.ID>?
  @State private var current: Page.ID?
  @State private var didTakeFocus = false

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
    .task {
      // The sidebar may still be settling and refuse the first request: asks a few times, and stops once a banner
      // has the focus (where the user's own press would also have put it).
      guard takesFocus, !didTakeFocus else { return }
      didTakeFocus = true
      // The start screen goes as soon as the banner has its art.
      try? await Task.sleep(for: .milliseconds(400))
      navigationState.isStarting = false
      for _ in 0..<40 where focused == nil {
        try? await Task.sleep(for: .milliseconds(100))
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
      .modifier(HeroArtFades())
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

/// A banner's call to action, white while the banner has the focus.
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
