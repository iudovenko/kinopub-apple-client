//
//  WallListRow.swift
//  KinoPubAppleClient
//
//  A row of a TV wall that is a list, not a grid («Продолжить › Все», «Новые серии › Все»): the 16:9 frame, the title,
//  where you are, the date and «▶ Смотреть», sized by `ChromeMetrics.wallRow*`. No platter: in focus the frame lifts as
//  every card of a TV and the row gets a faint highlight inside its own bounds, so «Смотреть» beside it is never
//  covered. Touch screens keep their own rows.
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
  /// «сегодня», «24 дек.» at the end of the row.
  var detail: String?
  let isOpening: Bool
  let menu: TitleMenu
  let rowIdentifier: String
  let playIdentifier: String
  let onOpen: () -> Void
  let onPlay: () -> Void

  @Environment(\.chromeMetrics) private var metrics

  var body: some View {
    HStack(spacing: 32) {
      Button(action: onOpen) {
        WallListRowLabel(thumbnail: thumbnail, progress: progress, title: title, lines: lines, detail: detail)
      }
      .cardButtonStyle()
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
      .accessibilityLabel(Text("Continue_Watch"))
      .accessibilityIdentifier(playIdentifier)
    }
  }
}

/// One line under a row's title, with the scores after it when given.
struct WallListRowLine {
  let text: Text
  let spoken: String
  var ratings: TitleRatings?
  /// Brighter than the others (a show updated since the last view).
  var isProminent = false
}

private struct WallListRowLabel: View {
  let thumbnail: URL?
  let progress: Double?
  let title: String
  let lines: [WallListRowLine]
  let detail: String?
  @Environment(\.chromeMetrics) private var metrics
  @Environment(\.isFocused) private var isFocused

  var body: some View {
    let size = metrics.wallRowThumbSize ?? CGSize(width: 142, height: 80)
    let shape = RoundedRectangle(cornerRadius: metrics.posterCornerRadius, style: .continuous)
    HStack(spacing: 32) {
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
          .foregroundStyle(Color.KinoPub.text)
          .lineLimit(1)
        ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
          line.text
            .font(.system(size: metrics.wallRowTextSize, weight: line.isProminent ? .semibold : .regular))
            .foregroundStyle(line.isProminent || isFocused ? Color.KinoPub.text : Color.KinoPub.subtitle)
            .lineLimit(1)
            .accessibilityLabel(Text(verbatim: [line.spoken, line.ratings?.spokenText()].compactMap { $0 }
              .joined(separator: ", ")))
            .trailingRatings(line.ratings, style: .inline, size: metrics.wallRowTextSize - 1, textFirst: true)
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      if let detail {
        Text(verbatim: detail)
          .font(.system(size: metrics.wallRowTextSize))
          .foregroundStyle(isFocused ? Color.KinoPub.text : Color.KinoPub.subtitle)
          .lineLimit(1)
          .fixedSize()
      }
    }
    .padding(16)
    // The focus: a faint highlight inside the row's own bounds (the frame lifts by itself), never a platter over its
    // neighbours.
    .background(Color.white.opacity(isFocused ? 0.14 : 0.04), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    .contentShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    .animation(.easeOut(duration: 0.15), value: isFocused)
  }
}
