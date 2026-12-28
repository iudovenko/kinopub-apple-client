//
//  MediaItemTVHeader.swift
//  KinoPubAppleClient
//
//  Apple TV title page header (docs/specs/tvos.md §1.4, board 5, ★A): laid out as in the Apple TV app: the title's
//  art across the screen, the name and the actions at the bottom left, the plot (the rest in a sheet) with the year,
//  genres, ratings and quality at the bottom right. The primary button and the bookmarks menu are the
//  ones the iPhone / iPad card uses (MediaItemActions.swift), in TV sizes.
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

  private enum Focus: Hashable { case primary, fromStart, watchLater, bookmarks, trailer, plot }

  @State private var isShown = false

  private var item: MediaItem { model.knownItem ?? model.mediaItem }
  private static let style = MediaItemActionStyle(labelFont: .system(size: 29, weight: .semibold), iconSide: 36,
                                                  controlSize: .regular, fillsWidth: false, sizesToFit: true)

  var body: some View {
    HStack(alignment: .bottom, spacing: 80) {
      titleColumn
        .frame(maxWidth: .infinity, alignment: .leading)
        // The whole width: the season tabs under it reach further right than the buttons do.
        .focusSection()
      aboutColumn
        .frame(width: 720, alignment: .leading)
        .modifier(TitleEntrance(isShown: isShown, order: 3))
    }
    .padding(.horizontal, metrics.titleInset)
    .padding(.bottom, 40)
    // And the gap between the columns: from any season up leads here.
    .focusSection()
    // A little short of the screen: the «Серии» row peeks at the bottom, so the page reads as one that scrolls.
    .frame(height: 940, alignment: .bottom)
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
        focus = model.playbackTarget == nil ? .watchLater : .primary
      }
    }
    .animation(.smooth(duration: 0.4), value: model.schedule)
    .sheet(isPresented: $showsPlot) { plotSheet }
  }

  /// Left, as in the Apple TV app: the name, then what to press.
  private var titleColumn: some View {
    VStack(alignment: .leading, spacing: 14) {
      VStack(alignment: .leading, spacing: 12) {
        Text(item.localizedTitle)
          .font(.system(size: 84, weight: .heavy))
          .foregroundStyle(.white)
          .lineLimit(2)
          .minimumScaleFactor(0.6)
          .accessibilityAddTraits(.isHeader)
          .accessibilityIdentifier("mediaItem.title")
        Text(verbatim: metaText)
          .font(.system(size: 26, weight: .medium))
          .foregroundStyle(.white.opacity(0.75))
          .lineLimit(1)
          .minimumScaleFactor(0.8)
          .accessibilityIdentifier("mediaItem.meta")
        release
      }
      .modifier(TitleEntrance(isShown: isShown, order: 0))
      buttons
        .padding(.top, 18)
        .modifier(TitleEntrance(isShown: isShown, order: 1))
      progress
        .padding(.top, 8)
        .modifier(TitleEntrance(isShown: isShown, order: 2))
    }
  }

  /// «Новая серия: среда, 30 декабря · С4 · Э11», once the schedule is known; quiet when there is no date.
  @ViewBuilder
  private var release: some View {
    if let next = model.nextRelease {
      let episode = ReleaseText.episode(next)
      HStack(spacing: 12) {
        Image(systemName: episode == nil ? "calendar" : "calendar.badge.clock")
        Text(verbatim: ReleaseText.headline(next))
        if let episode { Text(verbatim: episode).foregroundStyle(.white.opacity(0.65)) }
      }
      .font(.system(size: 24, weight: .semibold))
      .foregroundStyle(.white.opacity(episode == nil ? 0.65 : 1))
      .padding(.horizontal, episode == nil ? 0 : 20)
      .padding(.vertical, episode == nil ? 0 : 10)
      .background(.white.opacity(episode == nil ? 0 : 0.16), in: Capsule())
      .padding(.top, 6)
      .transition(.opacity)
      .accessibilityElement(children: .combine)
      .accessibilityIdentifier("title.release")
    }
  }

  /// Right: the plot (the whole of it in a sheet), then the facts in two quiet lines.
  private var aboutColumn: some View {
    VStack(alignment: .leading, spacing: 14) {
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
      HStack(spacing: 18) {
        TitleRatingsView(TitleRatings(kinopoisk: item.kinopoiskRating, imdb: item.imdbRating), style: .caption, size: 25)
          .accessibilityIdentifier("title.ratings")
        ForEach(chips, id: \.self) { chip in
          Text(verbatim: chip)
            .font(.system(size: 19, weight: .bold))
            .foregroundStyle(.white.opacity(0.8))
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .overlay { RoundedRectangle(cornerRadius: 6).strokeBorder(.white.opacity(0.5), lineWidth: 1.5) }
        }
      }
      .accessibilityIdentifier("title.techChips")
    }
    .focusSection()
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
        }
        .actionPlate(round: true, height: 66) { $0 }
        .focused($focus, equals: .fromStart)
        .accessibilityIdentifier("title.playFromStart")
      }
      MediaItemWatchLaterButton(model: model, side: Self.style.iconSide)
        .focused($focus, equals: .watchLater)
      MediaItemBookmarkMenu(model: model, compact: true, style: Self.style)
        .focused($focus, equals: .bookmarks)
      if item.trailer?.url?.isEmpty == false {
        PlayerLink(item: item, watchMode: .trailer) {
          Label("Trailer", systemImage: "play.rectangle")
            .labelStyle(.iconOnly)
            .font(.system(size: 29, weight: .semibold))
        }
        .actionPlate(round: true, height: 66) { $0 }
        .focused($focus, equals: .trailer)
        .accessibilityIdentifier("title.trailer")
      }
    }
  }

  /// The white line and «Чужие берега · осталось 24 мин» under the buttons.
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
    }
  }

  private var plotSheet: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 24) {
        // The remote scrolls only between focusable things: the text is one, the facts (a long list of voiceovers)
        // another.
        VStack(alignment: .leading, spacing: 24) {
          Text(item.localizedTitle)
            .font(.system(size: 48, weight: .bold))
          if !item.originalTitle.isEmpty, item.originalTitle != item.localizedTitle {
            Text(verbatim: item.originalTitle)
              .font(.system(size: 29, weight: .medium))
              .foregroundStyle(Color.KinoPub.subtitle)
          }
          Text(verbatim: item.plot)
            .font(.system(size: 29))
            .lineSpacing(6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .focusable()
        MediaItemInfoCard(model: model)
          .focusable()
        if model.schedule != nil {
          Text("Schedule_Source")
            .font(.system(size: 22))
            .foregroundStyle(Color.KinoPub.subtitle)
        }
      }
      .frame(maxWidth: 1200, alignment: .leading)
      .padding(60)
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

    var body: some View {
      configuration.label
        .background {
          RoundedRectangle(cornerRadius: 20, style: .continuous)
            .fill(.white.opacity(isFocused ? 0.2 : 0))
            .padding(-18)
        }
        .animation(.easeOut(duration: 0.15), value: isFocused)
    }
  }
}
#endif
