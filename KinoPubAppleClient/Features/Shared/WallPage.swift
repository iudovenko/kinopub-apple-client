//
//  WallPage.swift
//  KinoPubAppleClient
//
//  A pushed page that is a wall of cards (a collection, a genre, «Все ›» of a shelf, the history). A TV puts the name
//  in big letters on top, its controls at the far end, all over the focused card's colours, as the library; an iPhone
//  and an iPad put it on a big frame (`ArtScroll`); on a Mac the title bar has the name and the page is plain.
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
  /// The frame an iPhone and an iPad start the page with; nil while it is not known yet.
  var art: PageArt?
  /// false: nothing was found or the load failed, so there is nothing to show a frame of.
  var hasArt = true
  /// Not on a Mac.
  @ViewBuilder let controls: () -> Controls
  @ViewBuilder let content: () -> Content

  @Environment(\.chromeMetrics) private var metrics
  @Environment(\.screenInset) private var screenInset
  @State private var focused = FocusedArt()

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
        .environment(\.focusedArt, focused)
        .background { FocusedArtBackdrop(art: focused) }
        .onChange(of: firstArt, initial: true) { focused.show(firstArt) }
      } else if metrics.showsArtHeaders {
        ArtScroll(title: title, art: art, showsArt: hasArt) {
          VStack(alignment: .leading, spacing: 14) {
            PageHeadline(title: title, subtitle: subtitle)
            ScrollView(.horizontal) {
              HStack(spacing: 10) { controls() }
            }
            .scrollIndicators(.never)
            .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
            .shelfScrollClip()
          }
        } content: {
          content()
        }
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
    .font(metrics.chipTextSize.map { .system(size: $0, weight: .semibold) }
          ?? (metrics.showsArtHeaders ? .subheadline.weight(.semibold) : .title3.weight(.bold)))
    .modifier(ControlGlass())
  }
}

/// The glass capsule of a control on a page's art (an iPhone and an iPad).
struct ControlGlass: ViewModifier {
  @Environment(\.chromeMetrics) private var metrics

  func body(content: Content) -> some View {
    if metrics.showsArtHeaders {
      content
        .foregroundStyle(Color.KinoPub.text)
        .padding(.horizontal, 16)
        .frame(height: 38)
        .glassEffect(.regular.interactive(), in: Capsule())
        .frame(minHeight: 44)
        .contentShape(Capsule())
    } else {
      content
    }
  }
}

/// What a capsule switch lies on: glass over a page's art, a quiet grey elsewhere.
struct SwitchBacking: ViewModifier {
  @Environment(\.chromeMetrics) private var metrics

  func body(content: Content) -> some View {
    if metrics.showsArtHeaders {
      content.glassEffect(.regular, in: Capsule())
    } else {
      content.background(Color(white: 118 / 255).opacity(0.24), in: Capsule())
    }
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
    .modifier(SwitchBacking())
    .sensoryFeedback(.selection, trigger: selected)
    .fixedSize()
  }
}
