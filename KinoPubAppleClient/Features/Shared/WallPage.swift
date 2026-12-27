//
//  WallPage.swift
//  KinoPubAppleClient
//
//  A pushed page that is a wall of cards (a collection, a genre, «Все ›» of a shelf, the history). A TV puts the name
//  in big letters on top, its controls at the far end, all over the focused card's colours, as the library; elsewhere
//  the navigation bar has the name and the page is plain.
//

import SwiftUI
import KinoPubUI

struct WallPage<Controls: View, Content: View>: View {
  let title: Text
  var subtitle: Text?
  /// A picture beside the name (a collection's cover).
  var cover: URL?
  /// The page's colours until a card has the focus.
  var firstArt: URL?
  /// Only a TV shows them here.
  @ViewBuilder let controls: () -> Controls
  @ViewBuilder let content: () -> Content

  @Environment(\.chromeMetrics) private var metrics
  @Environment(\.screenInset) private var screenInset
  @State private var art = FocusedArt()

  var body: some View {
    Group {
      if let size = metrics.libraryTitleSize {
        ScrollView {
          VStack(alignment: .leading, spacing: 14) {
            headline(size: size)
            content()
          }
          .padding(.vertical, metrics.screenVerticalInset)
        }
        .fullBleedContent()
        .environment(\.focusedArt, art)
        .background { FocusedArtBackdrop(art: art) }
        .onChange(of: firstArt, initial: true) { art.show(firstArt) }
      } else {
        ScrollView { content() }
          .background(Color.KinoPub.background)
      }
    }
    .hidesNavigationBar(!metrics.tabRootShowsTitle)
  }

  private func headline(size: CGFloat) -> some View {
    HStack(alignment: .bottom, spacing: 40) {
      if let cover {
        Color.KinoPub.skeleton
          .frame(width: 320, height: 180)
          .overlay {
            CachedImage(url: cover) { phase in
              if case .success(let image) = phase { image.resizable().scaledToFill() }
            }
          }
          .clipShape(RoundedRectangle(cornerRadius: metrics.posterCornerRadius, style: .continuous))
          .accessibilityHidden(true)
      }
      VStack(alignment: .leading, spacing: 6) {
        title
          .font(.system(size: size, weight: .heavy))
          .foregroundStyle(Color.KinoPub.text)
          .lineLimit(2)
          .minimumScaleFactor(0.6)
          .accessibilityAddTraits(.isHeader)
        if let subtitle {
          subtitle
            .font(.system(size: metrics.chipTextSize ?? 17, weight: .medium))
            .foregroundStyle(.white.opacity(0.7))
            .lineLimit(1)
        }
      }
      Spacer(minLength: 0)
      controls()
    }
    .padding(.horizontal, screenInset)
    // From any card of the first row, up leads to the controls at the far end.
    .focusGroup()
  }
}

/// «По просмотрам ⌄»: the label of an order menu on a wall page.
struct WallMenuLabel: View {
  let title: LocalizedStringKey
  @Environment(\.chromeMetrics) private var metrics

  var body: some View {
    HStack(spacing: 8) {
      Text(title)
      Image(systemName: "chevron.down").font(.caption.weight(.bold))
    }
    .font(metrics.chipTextSize.map { .system(size: $0, weight: .semibold) } ?? .title3.weight(.bold))
  }
}

/// A capsule switch: the shown value is a white pill with black text.
struct SegmentSwitch<Value: Hashable>: View {
  let values: [Value]
  @Binding var selected: Value
  /// `<prefix>.<value>`.
  let identifierPrefix: String
  let title: (Value) -> LocalizedStringKey
  @Environment(\.chromeMetrics) private var metrics

  var body: some View {
    HStack(spacing: 2) {
      ForEach(values, id: \.self) { value in
        let isSelected = value == selected
        Button { withAnimation(.snappy) { selected = value } } label: {
          Text(title(value))
            .font(metrics.chipTextSize.map { .system(size: $0, weight: .semibold) } ?? .subheadline.weight(.semibold))
            .foregroundStyle(isSelected ? Color.black : Color.KinoPub.text)
            .lineLimit(1)
            .padding(.horizontal, metrics.chipPadding ?? 14)
            .frame(minHeight: metrics.chipHeight ?? 32)
            .background { if isSelected { Capsule().fill(Color.white) } }
            .contentShape(Capsule())
        }
        .chipButtonStyle()
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("\(identifierPrefix).\(value)")
      }
    }
    .padding(3)
    .background(Color(white: 118 / 255).opacity(0.24), in: Capsule())
    .sensoryFeedback(.selection, trigger: selected)
    .fixedSize()
  }
}
