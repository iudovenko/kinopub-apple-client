//
//  WallListRow.swift
//  KinoPubAppleClient
//
//  A row of a TV wall that is a list, not a grid («Продолжить › Все», «Новые серии › Все»): the 16:9 frame, the title,
//  where you are with the date at the end of that line, and «▶ Смотреть» right after the text, sized by
//  `ChromeMetrics.wallRow*`. Nothing behind the row, at rest or in focus: the frame lifts as every card of a TV, the
//  row's text brightens while either of its buttons has the focus, and «Смотреть» turns white in its own focus
//  (docs/specs/tvos-1.3-polish.md). Touch screens keep their own rows.
//

import SwiftUI
import KinoPubUI

struct WallListRow: View {
  let thumbnail: URL?
  /// The green line on the frame; nil: none.
  var progress: Double?
  let title: String
  /// «Сезон 2, серия 4 · осталось 24 мин» (with the scores after it), «+3 серии · 12 дек.».
  let lines: [WallListRowLine]
  /// «сегодня», «24 дек.»: closes the first line («… · осталось 24 мин · сегодня»).
  var detail: String?
  let isOpening: Bool
  let menu: TitleMenu
  let rowIdentifier: String
  let playIdentifier: String
  let onOpen: () -> Void
  let onPlay: () -> Void

  @Environment(\.chromeMetrics) private var metrics
  /// The row's two buttons share one focus look: the text lights up whichever of them has it.
  @FocusState private var focus: Part?

  private enum Part: Hashable { case open, play }

  var body: some View {
    HStack(spacing: metrics.wallRowGap) {
      Button(action: onOpen) {
        WallListRowLabel(thumbnail: thumbnail, progress: progress, title: title, lines: displayLines,
                         isActive: focus != nil)
      }
      .cardButtonStyle()
      .focused($focus, equals: .open)
      .accessibilityElement(children: .combine)
      .accessibilityIdentifier(rowIdentifier)
      .titleActions(menu)
      Button(action: onPlay) {
        HStack(spacing: 10) {
          if isOpening {
            ProgressView()
          } else {
            Image(systemName: "play.fill")
          }
          Text("Continue_Watch")
        }
        .font(.system(size: metrics.wallRowTextSize, weight: .semibold))
        .foregroundStyle(Color.KinoPub.text)
        .padding(.horizontal, metrics.chipPadding ?? 18)
        .frame(height: metrics.chipHeight ?? 38)
        .fixedSize()
        .chipGlass()
      }
      .chipButtonStyle()
      .focused($focus, equals: .play)
      .accessibilityLabel(Text("Continue_Watch"))
      .accessibilityIdentifier(playIdentifier)
      Spacer(minLength: 0)
    }
  }

  /// The date joins the first line instead of floating alone at the row's far end.
  private var displayLines: [WallListRowLine] {
    guard let detail, var first = lines.first else { return lines }
    first.text = first.text + Text(verbatim: " · \(detail)")
    first.spoken += ", \(detail)"
    return [first] + lines.dropFirst()
  }
}

/// One line under a row's title, with the scores after it when given.
struct WallListRowLine {
  var text: Text
  var spoken: String
  var ratings: TitleRatings?
  /// Brighter than the others (a show updated since the last view).
  var isProminent = false
}

private struct WallListRowLabel: View {
  let thumbnail: URL?
  let progress: Double?
  let title: String
  let lines: [WallListRowLine]
  /// The row has the focus (on the frame or on «Смотреть»).
  let isActive: Bool
  @Environment(\.chromeMetrics) private var metrics

  var body: some View {
    let size = metrics.wallRowThumbSize ?? CGSize(width: 142, height: 80)
    let shape = RoundedRectangle(cornerRadius: metrics.posterCornerRadius, style: .continuous)
    HStack(spacing: metrics.wallRowGap) {
      Color(white: 0.12)
        .frame(width: size.width, height: size.height)
        .overlay {
          CachedImage(url: thumbnail) { phase in
            if case .success(let image) = phase { image.resizable().scaledToFill() }
          }
        }
        .overlay(alignment: .bottom) {
          if let progress, progress > 0 {
            ProgressLine(progress: max(progress, 0.06), height: 5)
              .clipShape(Capsule())
              .padding(.horizontal, 14)
              .padding(.bottom, 12)
          }
        }
        .clipShape(shape)
        .contentShape(shape)
        .artworkLift(cornerRadius: metrics.posterCornerRadius)
      VStack(alignment: .leading, spacing: 8) {
        Text(verbatim: title)
          .font(.system(size: metrics.wallRowTitleSize, weight: .semibold))
          .foregroundStyle(isActive ? Color.KinoPub.text : Color.KinoPub.text.opacity(0.85))
          .lineLimit(1)
        ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
          line.text
            .font(.system(size: metrics.wallRowTextSize, weight: line.isProminent ? .semibold : .regular))
            .foregroundStyle(line.isProminent || isActive ? Color.KinoPub.text : Color.KinoPub.subtitle)
            .lineLimit(1)
            .accessibilityLabel(Text(verbatim: [line.spoken, line.ratings?.spokenText()].compactMap { $0 }
              .joined(separator: ", ")))
            .trailingRatings(line.ratings, style: .inline, size: metrics.wallRowTextSize - 1, textFirst: true)
        }
      }
      .frame(width: metrics.wallRowTextWidth, alignment: .leading)
    }
    .contentShape(Rectangle())
    .animation(.easeOut(duration: 0.15), value: isActive)
  }
}
