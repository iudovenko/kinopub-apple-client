//
//  ContinueAllView.swift
//  KinoPubAppleClient
//
//  «Продолжить» › «Все»: every started title, one row each, newest first — to get back to a show, not to dig through
//  every episode (the per-episode history is in Profile). Pushed from Home and shares its model.
//  A TV shows the same rows at its sizes under a wall's big name (docs/specs/tvos-1.3.md §12a), the switch at the far end.
//

import SwiftUI
import KinoPubUI
import KinoPubBackend

struct ContinueAllView: View {
  @Environment(ContinueWatchingModel.self) private var model: ContinueWatchingModel?
  @Environment(NavigationState.self) private var navigationState
  @Environment(\.appContext) private var appContext
  @Environment(\.titleNavigation) private var titleNavigation
  @Environment(\.screenInset) private var screenInset
  @Environment(\.chromeMetrics) private var metrics
  @State private var kind: Kind = .all
  @FocusState private var focusedKind: Kind?
  /// The row whose frame has the focus (a TV's wall).
  @FocusState private var focusedRow: Int?
  @Environment(\.horizontalSizeClass) private var sizeClass
  /// The narrowest caption column of the rows, measured: the list picks one caption form for every row.
  @State private var captionWidth: CGFloat = 0
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize
  @ScaledMetric(relativeTo: .subheadline) private var captionSize: CGFloat = 14

  /// «Сезон 4, серия 8 · осталось 9 мин» on every row when all of them fit (not at Accessibility text sizes),
  /// else «С4 · Э8 · …» on every row.
  private var fullCaption: Bool {
    !dynamicTypeSize.isAccessibilitySize && ContinueItem.fullCaptionsFit(rows, width: captionWidth, fontSize: captionSize)
  }

  enum Kind: Hashable, CaseIterable {
    case all, series, movies
    var title: LocalizedStringKey {
      switch self {
      case .all: "Continue_Filter_All"
      case .series: "Continue_Filter_Series"
      case .movies: "Continue_Filter_Movies"
      }
    }
  }

  private var rows: [ContinueItem] {
    let all = model?.allTitles ?? []
    switch kind {
    case .all: return all
    case .series: return all.filter { $0.entry.isSeries }
    case .movies: return all.filter { !$0.entry.isSeries }
    }
  }

  var body: some View {
    Group {
      if metrics.wallTitleSize != nil {
        wall
      } else {
        list
      }
    }
    .navigationTitle("Continue_Title")
    .inlineLargeTitle()
    .accessibilityIdentifier("continue.all")
  }

  /// A TV: «Продолжить» in big letters with «7 фильмов и сериалов · по дате просмотра» under it and the switch at the
  /// far end (Up from the first row reaches it), then the list's rows at a TV's sizes: the frame lifts in focus, the
  /// row lights up a little; a press plays, «О сериале» beside it opens the page (docs/specs/tvos-1.3-ux.md).
  private var wall: some View {
    WallPage(title: Text("Continue_Title"), subtitle: Text("Continue_All_Subtitle \(model?.allTitles.count ?? 0)")) {
      kindSwitch
    } content: {
      LazyVStack(alignment: .leading, spacing: metrics.wallRowSpacing) {
        ForEach(rows) { item in
          WallListRow(thumbnail: Self.frame(item), progress: item.progress, title: item.displayTitle,
                      lines: [WallListRowLine(text: Text(verbatim: item.caption(spoken: true)),
                                              spoken: item.caption(spoken: true), ratings: item.displayRatings)],
                      detail: ContinueAllRow.lastSeenText(item), isSeries: item.entry.isSeries,
                      isOpening: model?.openingId == item.id,
                      menu: item.titleMenu(hide: { model?.hide(item) }),
                      rowIdentifier: "continue.row", pageIdentifier: "continue.row.page",
                      onPlay: { play(item) }, onOpenPage: { openPage(item) },
                      listFocus: $focusedRow, listID: item.id)
        }
      }
      .padding(.horizontal, screenInset)
      .padding(.top, metrics.cardFocusRoom)
      // Down from the switch at the far right lands on the first row, not on whichever row's frame the system found
      // nearest below it (it went to the fifth, scrolling the list).
      .defaultFocus($focusedRow, rows.first?.id, priority: .userInitiated)
      .focusGroup()
    }
  }

  private func play(_ item: ContinueItem) {
    Task { await model?.opening(item) { await navigationState.play($0, content: appContext.contentService) } }
  }

  private func openPage(_ item: ContinueItem) {
    titleNavigation.openPage(TitleSubject(id: item.id, isSeries: item.entry.isSeries, title: item.displayTitle))
  }

  private static func frame(_ item: ContinueItem) -> URL? {
    URL(string: item.entry.media?.thumbnail ?? item.entry.item.posters?.wide ?? item.entry.item.posters?.medium ?? "")
  }

  private var list: some View {
    ScrollView {
      LazyVStack(alignment: .leading, spacing: 10) {
        // Phone: the count on a line of its own, the switch across the width under it (side by side the count was cut).
        if sizeClass == .compact {
          VStack(alignment: .leading, spacing: 12) {
            countText
            kindSwitch
          }
          .padding(.bottom, 4)
        } else {
          HStack(alignment: .center, spacing: 12) {
            countText
              .frame(maxWidth: .infinity, alignment: .leading)
            kindSwitch
          }
          .padding(.bottom, 4)
        }
        ForEach(rows) { item in
          ContinueAllRow(item: item, isOpening: model?.openingId == item.id, fullCaption: fullCaption,
                         captionSize: captionSize,
                         onCaptionWidth: { width in
                           if captionWidth == 0 || width < captionWidth { captionWidth = width }
                         },
                         onPlay: { play(item) },
                         onOpenPage: { openPage(item) },
                         menu: item.titleMenu(hide: { model?.hide(item) }))
        }
      }
      .padding(.horizontal, screenInset)
      .padding(.vertical, 8)
    }
    .background(Color.KinoPub.background)
  }

  private var countText: some View {
    Text("Continue_All_Subtitle \(model?.allTitles.count ?? 0)")
      .font(.subheadline)
      .foregroundStyle(Color.KinoPub.subtitle)
      .lineLimit(1)
  }

  /// Все / Сериалы / Фильмы: the app's capsule switch (the shown one is a white pill with black text). A TV picks the
  /// one the focus rests on, as its top tabs (`selectsOnFocus`), and the remote coming in from the rows lands on the
  /// shown one, so coming up switches nothing.
  private var kindSwitch: some View {
    HStack(spacing: 2) {
      ForEach(Kind.allCases, id: \.self) { value in
        let isSelected = value == kind
        Button { pick(value) } label: {
          // A TV takes the kind chips' sizes and their focus, as the other walls' segments.
          Text(value.title)
            .font(metrics.chipTextSize.map { .system(size: $0, weight: .semibold) } ?? .subheadline.weight(.semibold))
            .padding(.horizontal, metrics.chipPadding ?? 14)
            .frame(maxWidth: sizeClass == .compact ? .infinity : nil, minHeight: metrics.chipHeight ?? 32)
            .chipSelection(isSelected)
            .contentShape(Capsule())
            .selectsOnFocus(isSelected: isSelected) { pick(value) }
        }
        .chipButtonStyle()
        .focused($focusedKind, equals: value)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("continue.filter.\(value)")
      }
    }
    .padding(3)
    .background(Color(white: 118 / 255).opacity(0.24), in: Capsule())
    .sensoryFeedback(.selection, trigger: kind)
    .fixedSize(horizontal: sizeClass != .compact, vertical: true)
    .onChange(of: focusedKind) { old, new in
      if old == nil, let new, new != kind { focusedKind = kind }
    }
  }

  private func pick(_ value: Kind) {
    withAnimation(.snappy) { kind = value }
  }
}

/// A frame with the progress, the title, where you are and when, «▶ Смотреть» and «⋯». The row opens the title
/// page; «Смотреть» plays from where you stopped.
private struct ContinueAllRow: View {
  let item: ContinueItem
  let isOpening: Bool
  let fullCaption: Bool
  let captionSize: CGFloat
  let onCaptionWidth: (CGFloat) -> Void
  let onPlay: () -> Void
  let onOpenPage: () -> Void
  let menu: TitleMenu
  @Environment(\.horizontalSizeClass) private var sizeClass

  private var thumbnailURL: URL? {
    URL(string: item.entry.media?.thumbnail ?? item.entry.item.posters?.wide ?? item.entry.item.posters?.medium ?? "")
  }

  var body: some View {
    if sizeClass == .compact { phoneBody } else { padBody }
  }

  /// Phone: the whole row plays (▶ on the frame says so), «⋯» has the rest; where you are on two lines, so the episode
  /// code is never cut. No scores here.
  private var phoneBody: some View {
    HStack(spacing: 12) {
      Button(action: onPlay) {
        HStack(spacing: 12) {
          thumbnail
            .overlay {
              if isOpening {
                ProgressView().tint(.white)
              } else {
                Image(systemName: "play.fill")
                  .font(.system(size: 13, weight: .bold))
                  .foregroundStyle(.white)
                  .frame(width: 30, height: 30)
                  .background(.black.opacity(0.45), in: Circle())
              }
            }
          VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: item.displayTitle)
              .font(.system(size: 16, weight: .semibold))
              .foregroundStyle(Color.KinoPub.text)
              .lineLimit(1)
            Text(verbatim: item.phoneWhereLine)
              .font(.system(size: 13))
              .foregroundStyle(Color.KinoPub.subtitle)
              .lineLimit(1)
            if let left = item.phoneLeftLine {
              Text(verbatim: left)
                .font(.system(size: 13))
                .foregroundStyle(Color.KinoPub.subtitle)
                .lineLimit(1)
            }
          }
          .frame(maxWidth: .infinity, alignment: .leading)
        }
        .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .accessibilityElement(children: .combine)
      .accessibilityLabel(Text(verbatim: "\(item.displayTitle), \(item.caption(spoken: true))"))
      .accessibilityHint(Text("Continue_Watch"))
      .accessibilityIdentifier("continue.row")
      .titleActions(menu)
      moreButton
    }
    .padding(8)
    .padding(.trailing, -4)
    .frame(minHeight: 88)
    .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    .overlay { RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.white.opacity(0.08), lineWidth: 0.5) }
  }

  private var moreButton: some View {
    TitleActionsMenu(menu) {
      Image(systemName: "ellipsis")
        .font(.subheadline.weight(.bold))
        .foregroundStyle(Color.KinoPub.text)
        .frame(width: sizeClass == .compact ? 32 : 36, height: sizeClass == .compact ? 32 : 36)
        .glassEffect(.regular, in: Circle())
        .frame(width: 44, height: 44)
        .contentShape(Circle())
    }
    .menuStyle(.button)
    .buttonStyle(.plain)
    .accessibilityLabel(Text("Continue_More"))
    .accessibilityIdentifier("continue.row.more")
    .duplicatesLongPressMenu()
  }

  private var padBody: some View {
    HStack(spacing: 16) {
      Button(action: onOpenPage) {
        HStack(spacing: 16) {
          thumbnail
          VStack(alignment: .leading, spacing: 3) {
            Text(verbatim: item.displayTitle)
              .font(.system(size: 17, weight: .semibold))
              .foregroundStyle(Color.KinoPub.text)
              .lineLimit(1)
            Text(verbatim: item.caption(spoken: fullCaption))
              .font(.system(size: captionSize))
              .foregroundStyle(Color.KinoPub.subtitle)
              .lineLimit(1)
              .accessibilityLabel(Text(verbatim: [item.caption(spoken: true), item.displayRatings.spokenText()]
                .compactMap { $0 }.joined(separator: ", ")))
              .trailingRatings(item.displayRatings, style: .inline, size: captionSize - 1, textFirst: true)
          }
          .frame(maxWidth: .infinity, alignment: .leading)
          .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { onCaptionWidth($0) }
          if sizeClass == .regular, let when = lastSeenText {
            Text(verbatim: when)
              .font(.system(size: 14))
              .foregroundStyle(Color.KinoPub.subtitle)
          }
        }
        .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .accessibilityElement(children: .combine)
      .accessibilityIdentifier("continue.row")
      .titleActions(menu)
      Button(action: onPlay) {
        HStack(spacing: 6) {
          if isOpening {
            ProgressView().controlSize(.small).tint(.black)
          } else {
            Image(systemName: "play.fill").font(.system(size: 12))
          }
          if sizeClass == .regular { Text("Continue_Watch") }
        }
        .font(.system(size: 15, weight: .semibold))
        .foregroundStyle(.black)
        .padding(.horizontal, sizeClass == .regular ? 18 : 12)
        .frame(height: 38)
        .background(Color.white, in: Capsule())
      }
      .buttonStyle(.plain)
      .accessibilityLabel(Text("Continue_Watch"))
      .accessibilityIdentifier("continue.row.play")
      moreButton
    }
    .padding(8)
    .padding(.trailing, 4)
    .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    .overlay { RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.white.opacity(0.08), lineWidth: 0.5) }
  }

  private var thumbnail: some View {
    Color(white: 0.12)
      .frame(width: sizeClass == .regular ? 142 : 128, height: sizeClass == .regular ? 80 : 72)
      .overlay {
        CachedImage(url: thumbnailURL) { phase in
          if case .success(let image) = phase { image.resizable().scaledToFill() }
        }
      }
      .overlay(alignment: .bottom) {
        if let progress = item.progress, progress > 0 {
          ProgressLine(progress: max(progress, 0.06), height: 3)
            .clipShape(Capsule())
            .padding(.horizontal, 8)
            .padding(.bottom, 6)
        }
      }
      .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
  }

  private var lastSeenText: String? { Self.lastSeenText(item) }

  /// «сегодня», «вчера», «10 дек.».
  static func lastSeenText(_ item: ContinueItem) -> String? {
    guard let seconds = item.entry.lastSeen, seconds > 0 else { return nil }
    let date = Date(timeIntervalSince1970: TimeInterval(seconds))
    let calendar = Calendar.current
    if calendar.isDateInToday(date) { return String(localized: "Continue_Today") }
    if calendar.isDateInYesterday(date) { return String(localized: "Continue_Yesterday") }
    return date.formatted(.dateTime.day().month(.abbreviated))
  }
}

extension ContinueItem {
  /// Phone «Все», first caption line: «С2 · Э4 · Чужие берега» (the code whole, the name cut), «Далее: С4 · Э8»,
  /// «Фильм».
  var phoneWhereLine: String {
    guard let label = episodeLabel else { return String(localized: "Continue_Movie") }
    if isNext { return String(localized: "Continue_Next") + ": " + label }
    if let name = entry.media?.title?.trimmingCharacters(in: .whitespaces), !name.isEmpty {
      return label + " · " + name
    }
    return label
  }

  /// Second line: «осталось 24 мин» (nothing for the next, not yet started episode).
  var phoneLeftLine: String? {
    isNext ? nil : ContinueTimeLeft.text(time: entry.time, duration: entry.media?.duration)
  }
}
