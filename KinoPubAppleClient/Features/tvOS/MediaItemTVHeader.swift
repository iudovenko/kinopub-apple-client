//
//  MediaItemTVHeader.swift
//  KinoPubAppleClient
//
//  Apple TV title page header (docs/specs/tvos-title-header-redo.md): over the page's `TitleStage` art, one column
//  `titleColumnWidth` wide at the bottom left, as the Apple TV app's product page: title 96 pt, the original title
//  29 pt, year · seasons / runtime · genres · country, KP / IMDb and the quality chips, TVmaze's release line, three
//  lines of the plot (the rest in a sheet), the actions and the green progress. The same for a movie and a series; Up
//  from the actions leads to the plot when it is cut short (only then it takes the focus), else to the tabs. The primary button and the bookmarks menu are the ones the iPhone / iPad card
//  uses (MediaItemActions.swift), in TV sizes.
//

#if os(tvOS)
import SwiftUI
import KinoPubUI
import KinoPubBackend

struct MediaItemTVHeader: View {
  let model: MediaItemModel
  let onPlayFromStart: (any PlayableItem) -> Void
  /// Some control of the header has got the focus.
  let onFocus: () -> Void
  @Environment(\.chromeMetrics) private var metrics
  @FocusState private var focus: Focus?
  @State private var showsPlot = false
  /// The plot's shown lines and the whole of it, measured (see `plotText`).
  @State private var plotHeights = (shown: CGFloat(0), whole: CGFloat(0))

  private enum Focus: Hashable { case primary, fromStart, bookmarks, trailer, plot }

  /// What the opening screen knew until the details come: the name and the art show at once.
  private var item: MediaItem { model.knownItem ?? model.mediaItem }
  private static let style = MediaItemActionStyle(labelFont: .system(size: 29, weight: .semibold), iconSide: 36,
                                                  controlSize: .regular, fillsWidth: false, sizesToFit: true,
                                                  unavailableIsCaption: true, primaryWhiteOnlyInFocus: true)

  @State private var isShown = false

  var body: some View {
    // The art is the page's `TitleStage`, fixed behind it.
    VStack(alignment: .leading, spacing: 0) {
      VStack(alignment: .leading, spacing: 0) {
        names
          .modifier(TitleEntrance(isShown: isShown, order: 0))
        plot
          .padding(.top, 26)
          .modifier(TitleEntrance(isShown: isShown, order: 1))
      }
      .frame(width: metrics.titleColumnWidth, alignment: .leading)
      // Over the art: a lift off it, whatever lies under the shade.
      .shadow(color: .black.opacity(0.5), radius: 14)
      .frame(maxWidth: .infinity, alignment: .leading)
      // Across the whole width over the buttons: Up from any of them lands on the plot (when it is cut short).
      .focusSection()
      VStack(alignment: .leading, spacing: 14) {
        buttons
          .modifier(TitleEntrance(isShown: isShown, order: 2))
        progress
          .padding(.top, 8)
          .modifier(TitleEntrance(isShown: isShown, order: 3))
      }
      .padding(.top, 34)
      .frame(maxWidth: .infinity, alignment: .leading)
      // The whole width: the season tabs under it reach further right than the buttons do.
      .focusSection()
    }
    .padding(.horizontal, metrics.titleInset)
    .padding(.bottom, 40)
    // Well short of the screen: «Серии» (or «Похожее») and the top of its first row show under it, so the page reads
    // as one that scrolls. The column grows upwards from the buttons.
    .frame(height: metrics.titleHeaderHeight, alignment: .bottom)
    .frame(maxWidth: .infinity)
    // Leaves as the episodes come up over the art; never quite clear: a TV gives no focus to what cannot be seen, and
    // there would be no way back up.
    .visualEffect { content, proxy in
      content.opacity(1 - min(max(-proxy.frame(in: .scrollView).minY / 500, 0), 0.97))
    }
    .onChange(of: model.knownItem != nil, initial: true) { _, known in if known { isShown = true } }
    .onChange(of: focus) { old, new in if old == nil, new != nil { onFocus() } }
    .defaultFocus($focus, .primary)
    .task(id: model.itemLoaded) {
      // The primary button changes identity once the item loads; asks for the focus a few times (as Home's hero).
      guard model.itemLoaded else { return }
      for _ in 0..<8 where focus == nil {
        try? await Task.sleep(for: .milliseconds(250))
        focus = model.playbackTarget == nil ? .bookmarks : .primary
      }
    }
    .sheet(isPresented: $showsPlot) { plotSheet }
  }

  /// The name, the original one, the facts line, KP / IMDb with the quality chips and TVmaze's release line.
  private var names: some View {
    VStack(alignment: .leading, spacing: 0) {
      // One line at 96 or 76 pt; a longer name in two smaller lines, so the column never reaches up to the tabs.
      let sizes = metrics.titleNameSizes
      ViewThatFits(in: .horizontal) {
        ForEach(sizes.indices, id: \.self) { index in
          let isLast = index == sizes.count - 1
          titleText(size: sizes[index], lines: isLast ? 2 : 1)
            .minimumScaleFactor(isLast ? 0.8 : 1)
        }
      }
      if !item.originalTitle.isEmpty, item.originalTitle != item.localizedTitle {
        Text(verbatim: item.originalTitle)
          .font(.system(size: 29, weight: .semibold))
          .foregroundStyle(Color.KinoPub.subtitle)
          .lineLimit(1)
          .padding(.top, 2)
          .accessibilityIdentifier("title.originalTitle")
      }
      Text(verbatim: metaText)
        .font(.system(size: 28, weight: .medium))
        .foregroundStyle(.white.opacity(0.85))
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .padding(.top, 16)
        .accessibilityIdentifier("mediaItem.meta")
      ratingsRow
        .padding(.top, 12)
      // «Новая серия: среда, 30 декабря · С4 · Э11» and «Даты: TVmaze», once TVmaze has answered.
      TitleReleaseLine(model: model, textSize: 24)
        .padding(.top, 12)
    }
    // Its own height: the facts line would otherwise shrink to make room for the name's candidates.
    .fixedSize(horizontal: false, vertical: true)
    .animation(.smooth(duration: 0.4), value: model.schedule)
  }

  private func titleText(size: CGFloat, lines: Int) -> some View {
    Text(item.localizedTitle)
      .font(.system(size: size, weight: .heavy))
      .foregroundStyle(.white)
      .lineLimit(lines)
      .accessibilityAddTraits(.isHeader)
      .accessibilityIdentifier("mediaItem.title")
  }

  /// Three lines of the plot right above the buttons. Only a plot cut short takes the focus (the whole of it in a
  /// sheet); one that fits is plain text, and Up from the buttons goes past it.
  @ViewBuilder
  private var plot: some View {
    if !item.plot.isEmpty {
      if plotIsCut {
        Button { showsPlot = true } label: { plotText }
          .buttonStyle(PlotButtonStyle())
          .focused($focus, equals: .plot)
          .accessibilityIdentifier("title.plot.more")
      } else {
        plotText
          .foregroundStyle(.white.opacity(0.72))
          .accessibilityIdentifier("title.plot")
      }
    }
  }

  /// The plot in its lines, measured against the whole of it: `plotIsCut` when the whole is taller.
  private var plotText: some View {
    plotLines(metrics.titlePlotLines)
      .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { plotHeights.shown = $0 }
      .background(alignment: .topLeading) {
        plotLines(nil)
          .fixedSize(horizontal: false, vertical: true)
          .hidden()
          .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { plotHeights.whole = $0 }
      }
  }

  private func plotLines(_ limit: Int?) -> some View {
    Text(verbatim: item.plot)
      .font(.system(size: 27))
      .lineSpacing(3)
      .lineLimit(limit)
      .multilineTextAlignment(.leading)
      .frame(maxWidth: .infinity, alignment: .leading)
  }

  private var plotIsCut: Bool { plotHeights.whole > plotHeights.shown + 1 }

  /// KP / IMDb and the quality chips, under the facts.
  private var ratingsRow: some View {
    HStack(spacing: 18) {
      TitleRatingsView(TitleRatings(kinopoisk: item.kinopoiskRating, imdb: item.imdbRating), style: .caption, size: 25)
        .accessibilityIdentifier("title.ratings")
      ForEach(chips, id: \.self) { chip in
        Text(verbatim: chip)
          .font(.system(size: 20, weight: .bold))
          .foregroundStyle(.white.opacity(0.85))
          .padding(.horizontal, 9)
          .padding(.vertical, 3)
          .overlay { RoundedRectangle(cornerRadius: 7).strokeBorder(.white.opacity(0.6), lineWidth: 1.5) }
      }
    }
    .accessibilityIdentifier("title.techChips")
  }

  private var buttons: some View {
    HStack(spacing: 24) {
      MediaItemPrimaryButton(model: model, long: true, style: Self.style, onPlayFromStart: onPlayFromStart)
        .focused($focus, equals: .primary)
      if let target = model.playbackTarget, target.kind == .resume {
        Button { onPlayFromStart(target.item) } label: {
          Label("MediaItem_PlayFromStart", systemImage: "arrow.counterclockwise")
            .labelStyle(.iconOnly)
            .font(.system(size: 29, weight: .semibold))
            // The focused platter is white: a white icon would vanish on it.
            .foregroundStyle(focus == .fromStart ? Color.black : Color.white)
            .frame(minHeight: Self.style.iconSide)
        }
        // The bookmarks' glass capsule: the system circle was smaller than it (70 against 91 × 68).
        .buttonStyle(.glass)
        .buttonBorderShape(.capsule)
        .focused($focus, equals: .fromStart)
        .accessibilityIdentifier("title.playFromStart")
      }
      MediaItemBookmarkMenu(model: model, compact: true, style: Self.style, isFocused: focus == .bookmarks)
        .focused($focus, equals: .bookmarks)
      if item.trailer?.url?.isEmpty == false {
        PlayerLink(item: item, watchMode: .trailer) {
          Label("Trailer", systemImage: "play.rectangle")
            .labelStyle(.iconOnly)
            .font(.system(size: 29, weight: .semibold))
            .foregroundStyle(focus == .trailer ? Color.black : Color.white)
            .frame(minHeight: Self.style.iconSide)
        }
        .buttonStyle(.glass)
        .buttonBorderShape(.capsule)
        .focused($focus, equals: .trailer)
        .accessibilityIdentifier("title.trailer")
      }
    }
  }

  /// The green line and «Чужие берега · осталось 24 мин» under the buttons.
  @ViewBuilder
  private var progress: some View {
    let target = model.playbackTarget
    if let caption = MediaItemDescriptionCard.caption(for: target) {
      HStack(spacing: 16) {
        if let value = target?.progress, value > 0 {
          ProgressLine(progress: value, height: 6)
            .frame(width: 520, height: 6)
            .clipShape(Capsule())
        }
        Text(verbatim: caption)
          .font(.system(size: 24))
          .foregroundStyle(Color.KinoPub.subtitle)
      }
    } else {
      // Its room is kept: a movie's name and buttons stand where a series' do, not lower over the art.
      Text(verbatim: " ")
        .font(.system(size: 24))
        .hidden()
        .accessibilityHidden(true)
    }
  }

  private var plotSheet: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 24) {
        Text(item.localizedTitle)
          .font(.system(size: 48, weight: .bold))
        Text(verbatim: item.plot)
          .font(.system(size: 29))
          .lineSpacing(6)
        MediaItemInfoCard(model: model)
      }
      .frame(maxWidth: 1200, alignment: .leading)
      .padding(60)
      // The remote scrolls only between focusable things: the whole block takes the focus.
      .focusable()
    }
    .accessibilityIdentifier("title.plot.sheet")
  }

  /// «2019 · 2 сезона · Комедия, Фантастика · США».
  private var metaText: String {
    [item.year > 0 ? "\(item.year)" : nil,
     item.seasonsSummary ?? item.movieRuntime,
     item.genres.prefix(2).compactMap(\.title).joined(separator: ", "),
     item.countries.first?.title]
      .compactMap { $0 }
      .filter { !$0.isEmpty }
      .joined(separator: " · ")
  }

  /// Best quality, subtitles, AC3.
  private var chips: [String] {
    var result: [String] = []
    if let best = model.qualities.first { result.append(best) }
    if !model.subtitleNames.isEmpty { result.append("CC") }
    if (item.ac3 ?? 0) > 0 { result.append("AC3") }
    return result
  }
}
/// Plain text with no plate (docs/specs/tvos-title-header-redo.md, «The plot's focus»): at rest a secondary white, on
/// focus full white and a little larger, grown from its leading edge so it never leaves the column's line.
private struct PlotButtonStyle: ButtonStyle {
  func makeBody(configuration: ButtonStyleConfiguration) -> some View {
    Lift(configuration: configuration)
  }

  private struct Lift: View {
    let configuration: ButtonStyleConfiguration
    @Environment(\.isFocused) private var isFocused
    @ReducesMotion private var reduceMotion: Bool

    var body: some View {
      configuration.label
        .foregroundStyle(.white.opacity(isFocused ? 1 : 0.72))
        .scaleEffect(isFocused && !reduceMotion ? 1.04 : 1, anchor: .leading)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: isFocused)
    }
  }
}
#endif
