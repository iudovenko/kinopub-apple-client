//
//  WallPage.swift
//  KinoPubAppleClient
//
//  A pushed page that is a wall of cards («Все ›» of a shelf, a genre, the history; docs/specs/tvos-1.3.md §9). A TV
//  names it in big letters on top, with the count under the name and the page's own controls at the far end, all over
//  the focused card's colours; elsewhere the navigation bar names it and the page is plain.
//

import SwiftUI
import KinoPubUI

struct WallPage<Controls: View, Content: View>: View {
  let title: Text
  /// «24 тайтла» under the name.
  var subtitle: Text?
  /// The page's colours until a card has the focus.
  var firstArt: URL?
  /// Only a TV shows them here; elsewhere they stay where the screen puts them. Up from the cards under the name
  /// lands on them.
  @ViewBuilder let controls: () -> Controls
  /// Controls after those, reached only from the cards right under them or sideways (a menu in the title row would
  /// take the focus coming up from the cards: the system prefers it).
  var trailing: AnyView?
  @ViewBuilder let content: () -> Content

  @Environment(\.chromeMetrics) private var metrics
  @Environment(\.screenInset) private var screenInset
  @State private var art = FocusedArt()

  var body: some View {
    if let size = metrics.wallTitleSize {
      ScrollView {
        VStack(alignment: .leading, spacing: 14) {
          headline(size: size)
          content()
        }
        .padding(.vertical, metrics.screenVerticalInset)
      }
      .fullBleedContent()
      .focusedArtBackdrop(art)
      .onChange(of: firstArt, initial: true) { art.show(firstArt) }
      // The name is in the headline: no grey bar title over it.
      .hidesNavigationBar(true)
    } else {
      ScrollView { content() }
        .background(Color.KinoPub.background)
    }
  }

  private func headline(size: CGFloat) -> some View {
    HStack(alignment: .bottom, spacing: 24) {
      HStack(alignment: .bottom, spacing: 40) {
        VStack(alignment: .leading, spacing: 6) {
          title
            .font(.system(size: size, weight: .heavy))
            .foregroundStyle(Color.KinoPub.text)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("wall.title")
          if let subtitle {
            subtitle
              .font(.system(size: metrics.chipTextSize ?? 17, weight: .medium))
              .foregroundStyle(Color.KinoPub.subtitle)
              .lineLimit(1)
              .accessibilityIdentifier("wall.subtitle")
          }
        }
        Spacer(minLength: 0)
        controls()
      }
      // From any card of the first row under the name, Up leads to the controls at the far end.
      .focusGroup()
      if let trailing { trailing }
    }
    .padding(.horizontal, screenInset)
  }
}

/// «По просмотрам ⌄»: the label of a menu among a wall's controls.
struct WallMenuLabel: View {
  let title: LocalizedStringKey
  @Environment(\.chromeMetrics) private var metrics

  var body: some View {
    HStack(spacing: 8) {
      Text(title)
      Image(systemName: "chevron.down").font(.caption.weight(.bold))
    }
    .font(metrics.chipTextSize.map { .system(size: $0, weight: .semibold) } ?? .title3.weight(.bold))
    .foregroundStyle(Color.KinoPub.text)
    .lineLimit(1)
    // Beside the segment and «Фильтр» in a full row it would be squeezed to its chevron.
    .fixedSize()
  }
}
