//
//  MediaItemTVHeader.swift
//  KinoPubAppleClient
//
//  Apple TV title page header (docs/specs/tvos-1.3.md §2): over the page's `TitleStage` art, in two columns as in the
//  Apple TV app, the name about the middle of the screen. Left: title 96 pt, the original title 29 pt, year · seasons /
//  runtime · genres. Right, `titleAboutWidth` wide: four lines of the plot (the rest in a sheet), KP / IMDb and the
//  quality chips; a movie (no release line under its facts) has KP / IMDb and the chips under the facts instead, so
//  its plot stands alone beside the name. Under both: the actions and the green progress; Up from the actions leads to
//  the plot. The primary button and the bookmarks menu are the ones the
//  iPhone / iPad card uses (MediaItemActions.swift), in TV sizes.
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

  private enum Focus: Hashable { case primary, fromStart, bookmarks, trailer, plot }

  /// What the opening screen knew until the details come: the name and the art show at once.
  private var item: MediaItem { model.knownItem ?? model.mediaItem }
  private static let style = MediaItemActionStyle(labelFont: .system(size: 29, weight: .semibold), iconSide: 36,
                                                  controlSize: .regular, fillsWidth: false, sizesToFit: true,
                                                  unavailableIsButton: true)

  @State private var isShown = false

  var body: some View {
    // The art is the page's `TitleStage`, fixed behind it.
    VStack(alignment: .leading, spacing: 14) {
      // The plot's column starts level with the name and ends no lower than the facts (a short plot sits beside the
      // name, not in mid-air); the names keep to the bottom, by the buttons.
      HStack(alignment: .top, spacing: 80) {
        names
          .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
          .modifier(TitleEntrance(isShown: isShown, order: 0))
        aboutColumn
          .frame(width: metrics.titleAboutWidth, alignment: .leading)
          .frame(maxHeight: .infinity, alignment: .top)
          .modifier(TitleEntrance(isShown: isShown, order: 3))
      }
      .fixedSize(horizontal: false, vertical: true)
      // Across the whole width over the buttons: Up from any of them lands on the plot at the right.
      .focusSection()
      VStack(alignment: .leading, spacing: 14) {
        buttons
          .padding(.top, 18)
          .modifier(TitleEntrance(isShown: isShown, order: 1))
        progress
          .padding(.top, 8)
          .modifier(TitleEntrance(isShown: isShown, order: 2))
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      // The whole width: the season tabs under it reach further right than the buttons do.
      .focusSection()
    }
    .padding(.horizontal, metrics.titleInset)
    .padding(.bottom, 40)
    // Well short of the screen: «Серии» (or «Похожее») and the top of its first row show under it, so the page reads
    // as one that scrolls.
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

  /// Left, as in the Apple TV app: the name, the original one and the facts line; the actions go under both columns.
  private var names: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text(item.localizedTitle)
        .font(.system(size: 96, weight: .heavy))
        .foregroundStyle(.white)
        .lineLimit(2)
        .minimumScaleFactor(0.6)
        .accessibilityAddTraits(.isHeader)
        .accessibilityIdentifier("mediaItem.title")
      if !item.originalTitle.isEmpty, item.originalTitle != item.localizedTitle {
        Text(verbatim: item.originalTitle)
          .font(.system(size: 29, weight: .semibold))
          .foregroundStyle(Color.KinoPub.subtitle)
          .lineLimit(1)
          .accessibilityIdentifier("title.originalTitle")
      }
      Text(verbatim: metaText)
        .font(.system(size: 28, weight: .medium))
        .foregroundStyle(.white.opacity(0.85))
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .accessibilityIdentifier("mediaItem.meta")
      // «Новая серия: среда, 30 декабря · С4 · Э11» and «Даты: TVmaze», once TVmaze has answered.
      TitleReleaseLine(model: model, textSize: 24)
        .padding(.top, 6)
      if !isSeries {
        ratingsRow
          .padding(.top, 6)
      }
    }
    .animation(.smooth(duration: 0.4), value: model.schedule)
  }

  /// Right: four lines of the plot (the whole of it in a sheet), then KP / IMDb and the quality chips.
  private var aboutColumn: some View {
    VStack(alignment: .leading, spacing: 18) {
      if !item.plot.isEmpty {
        Button { showsPlot = true } label: {
          Text(verbatim: item.plot)
            .font(.system(size: 27))
            .lineSpacing(3)
            .lineLimit(4)
            .multilineTextAlignment(.leading)
            .foregroundStyle(.white.opacity(0.9))
        }
        .buttonStyle(PlotButtonStyle())
        .focused($focus, equals: .plot)
        .accessibilityIdentifier("title.plot.more")
      }
      if isSeries { ratingsRow }
    }
    // Over the brightest part of the art: the same lift off it as the name on the left.
    .shadow(color: .black.opacity(0.55), radius: 14)
  }

  /// KP / IMDb and the quality chips: under the plot for a series, under the facts for a movie.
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

  /// Seasons, or a kind that has them (the opening screen's item may not carry them yet).
  private var isSeries: Bool {
    item.seasons?.isEmpty == false || ["serial", "docuserial", "tvshow"].contains(item.type)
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
        }
        .buttonBorderShape(.circle)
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
        }
        .buttonBorderShape(.circle)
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
/// Plain text that shows its focus with a faint plate around it; the text itself does not move.
private struct PlotButtonStyle: ButtonStyle {
  func makeBody(configuration: ButtonStyleConfiguration) -> some View {
    Plate(configuration: configuration)
  }

  private struct Plate: View {
    let configuration: ButtonStyleConfiguration
    @Environment(\.isFocused) private var isFocused
    @ReducesMotion private var reduceMotion: Bool

    var body: some View {
      configuration.label
        .background {
          RoundedRectangle(cornerRadius: 20, style: .continuous)
            .fill(.white.opacity(isFocused ? 0.2 : 0))
            .padding(-18)
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: isFocused)
    }
  }
}
#endif
