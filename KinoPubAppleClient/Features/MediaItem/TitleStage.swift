//
//  TitleStage.swift
//  KinoPubAppleClient
//
//  Behind a TV's title page: the title's art across the whole screen. It stays put while the page scrolls and gives
//  way to its own colours, so the episodes are read over a calm background. On opening it settles from a little closer.
//

import SwiftUI
import KinoPubUI
import KinoPubBackend

/// How far the page is scrolled off its header, 0...1. An object: only the art follows it, not the page.
@MainActor
@Observable
final class TitleStageScroll {
  var progress: Double = 0
}

struct TitleStage: View {
  /// nil until something is known about the title.
  let item: MediaItem?
  let scroll: TitleStageScroll
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var settled = false

  var body: some View {
    ZStack {
      ArtBackdrop(url: item.flatMap(MediaItemBackdropView.imageURL))
      if let item {
        art(item)
          .scaleEffect(settled || reduceMotion ? 1 : 1.12)
          .opacity(1 - scroll.progress)
          .transition(.opacity)
          .onAppear { withAnimation(.easeOut(duration: 1.6)) { settled = true } }
      }
    }
    .animation(.easeOut(duration: 0.6), value: item == nil)
    .ignoresSafeArea()
    .allowsHitTesting(false)
    .accessibilityHidden(true)
  }

  private func art(_ item: MediaItem) -> some View {
    let hasWide = MediaItemBackdropView.hasWideImage(item)
    return Color.clear
      .overlay {
        CachedImage(url: MediaItemBackdropView.imageURL(item), transaction: Transaction(animation: .easeOut(duration: 0.6))) { phase in
          if case .success(let image) = phase {
            image.resizable().scaledToFill().blur(radius: hasWide ? 0 : 40, opaque: true)
          } else {
            Color.clear
          }
        }
      }
      .clipped()
      .modifier(HeroArtFades())
  }
}

/// Comes up into its place when the page opens, each part a little after the one above.
struct TitleEntrance: ViewModifier {
  let isShown: Bool
  let order: Int
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  func body(content: Content) -> some View {
    content
      // Not quite clear: a TV gives no focus to what cannot be seen.
      .opacity(isShown ? 1 : 0.02)
      .offset(y: isShown || reduceMotion ? 0 : 44)
      .animation(.smooth(duration: 0.7).delay(0.12 + 0.09 * Double(order)), value: isShown)
  }
}
