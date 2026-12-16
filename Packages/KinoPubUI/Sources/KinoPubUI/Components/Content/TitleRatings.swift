//
//  TitleRatings.swift
//
//  The one way every card shows Kinopoisk and IMDb scores: what counts as a score, the order (Kinopoisk first,
//  IMDb when it is the only one), the "8,3" formatting in the user's language and what VoiceOver says. Screens
//  only choose the style for their surface.
//

import SwiftUI
import KinoPubBackend

public struct TitleRatings: Hashable, Codable, Sendable {
  public enum Source: String, Hashable, Codable, Sendable { case kinopoisk, imdb }

  public struct Score: Hashable, Sendable {
    public let source: Source
    public let value: Double
  }

  public let kinopoisk: Double?
  public let imdb: Double?

  /// Missing, zero, negative, over 10 or not a number: not a score (the server sends 0 for "unknown").
  public init(kinopoisk: Double?, imdb: Double?) {
    self.kinopoisk = Self.valid(kinopoisk)
    self.imdb = Self.valid(imdb)
  }

  public init(_ item: MediaItem) {
    self.init(kinopoisk: item.kinopoiskRating, imdb: item.imdbRating)
  }

  private static func valid(_ value: Double?) -> Double? {
    guard let value, value.isFinite, value > 0, value <= 10 else { return nil }
    return value
  }

  /// Kinopoisk first.
  public var scores: [Score] {
    [kinopoisk.map { Score(source: .kinopoisk, value: $0) }, imdb.map { Score(source: .imdb, value: $0) }]
      .compactMap { $0 }
  }

  /// The one shown where only one fits: Kinopoisk, else IMDb.
  public var primary: Score? { scores.first }
  /// Only the first score (Kinopoisk, else IMDb), for a line with room for one.
  public var primaryOnly: TitleRatings? {
    guard let primary else { return nil }
    return primary.source == .kinopoisk ? TitleRatings(kinopoisk: primary.value, imdb: nil)
                                        : TitleRatings(kinopoisk: nil, imdb: primary.value)
  }

  public var isEmpty: Bool { scores.isEmpty }

  /// "8,3" in Russian, "8.3" in English: always one decimal.
  public static func format(_ value: Double, locale: Locale = .current) -> String {
    value.formatted(.number.precision(.fractionLength(1)).locale(locale))
  }

  /// «Кинопоиск 8,3, IMDb 8,5» for VoiceOver; nil without scores.
  public func spokenText(locale: Locale = .current) -> String? {
    guard !isEmpty else { return nil }
    return scores.map { "\($0.source.spokenName) \(Self.format($0.value, locale: locale))" }.joined(separator: ", ")
  }
}

public extension TitleRatings.Source {
  /// «КП» / "KP": the label beside the score.
  var shortName: String {
    switch self {
    case .kinopoisk: String(localized: "Rating_KP_Short", defaultValue: "КП")
    case .imdb: "IMDb"
    }
  }

  /// «Кинопоиск» / "Kinopoisk".
  var spokenName: String {
    switch self {
    case .kinopoisk: String(localized: "Rating_KP_Spoken", defaultValue: "Кинопоиск")
    case .imdb: "IMDb"
    }
  }

  /// The services' own colours, on the label only: the score stays white.
  var labelColor: Color {
    switch self {
    case .kinopoisk: Color(red: 1, green: 138 / 255, blue: 51 / 255)        // #FF8A33
    case .imdb: Color(red: 245 / 255, green: 197 / 255, blue: 24 / 255)     // #F5C518
    }
  }
}

/// Where the scores sit decides how they look.
public enum TitleRatingsStyle: Sendable {
  /// A small dark capsule over a poster (stays readable on any artwork).
  case poster
  /// Plain text on a card's dark scrim, beside the caption.
  case caption
  /// Plain text on the app's surface: list rows and the title page.
  case inline
}

/// Every score the title has, as the mockup draws it for the surface; nothing at all without scores. Hidden from
/// VoiceOver: each card says the scores in its own accessibility value (see `TitleRatings.spokenText`).
public struct TitleRatingsView: View {
  let ratings: TitleRatings
  let style: TitleRatingsStyle
  let size: CGFloat

  /// `size`: the text size of the caption / row line the scores end (12–14); posters size themselves.
  public init(_ ratings: TitleRatings, style: TitleRatingsStyle, size: CGFloat? = nil) {
    self.ratings = ratings
    self.style = style
    self.size = size ?? (style == .inline ? 13 : 12)
  }

  public var body: some View {
    if !ratings.isEmpty {
      Group {
        switch style {
        case .poster:
          // One line in a capsule on a big poster (≥ 132 pt), КП over IMDb on a small one (104 pt shelves, phone),
          // the first score alone only if even that does not fit.
          ViewThatFits(in: .horizontal) {
            posterLine
            posterStack
            if let primary = ratings.primary { posterStack(of: [primary]) }
          }
        case .caption, .inline:
          HStack(spacing: size * 0.55) {
            ForEach(ratings.scores, id: \.source) { score in
              label(score, size: size, weight: .semibold)
            }
          }
          .fixedSize()
        }
      }
      .accessibilityHidden(true)
    }
  }

  private var scoreColor: Color {
    switch style {
    case .poster: Color(white: 0.96)
    case .caption: .white.opacity(0.85)
    case .inline: Color.KinoPub.text
    }
  }

  private func label(_ score: TitleRatings.Score, size: CGFloat, weight: Font.Weight) -> some View {
    Text("\(Text(verbatim: score.source.shortName).foregroundStyle(score.source.labelColor)) \(Text(verbatim: TitleRatings.format(score.value)))")
      .font(.system(size: size, weight: weight))
      .foregroundStyle(scoreColor)
      .lineLimit(1)
      .fixedSize()
      // Hidden on the text itself too: a `.combine` parent (a poster card) still merged the hidden group's texts.
      .accessibilityHidden(true)
  }

  private var posterLine: some View {
    HStack(spacing: 7) {
      ForEach(ratings.scores, id: \.source) { label($0, size: 11.5, weight: .bold) }
    }
    .padding(.horizontal, 8)
    .frame(height: 21)
    .background(.black.opacity(0.6), in: Capsule())
    .background(.ultraThinMaterial, in: Capsule())
  }

  private var posterStack: some View { posterStack(of: ratings.scores) }

  private func posterStack(of scores: [TitleRatings.Score]) -> some View {
    VStack(alignment: .leading, spacing: 1) {
      ForEach(scores, id: \.source) { label($0, size: 10.5, weight: .bold) }
    }
    .padding(.horizontal, 6)
    .padding(.vertical, 3)
    // On artwork, not on a themed surface: always dark so it stays readable on a white poster.
    .background(.black.opacity(0.6), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
  }
}

public extension View {
  /// The scores in the poster's bottom-leading corner (✓ is top-trailing, «+N» top-leading), lifted above a
  /// progress line along the bottom.
  func posterRatings(_ ratings: TitleRatings, liftedForProgress: Bool) -> some View {
    overlay(alignment: .bottomLeading) {
      TitleRatingsView(ratings, style: .poster)
        .padding(.horizontal, 7)
        .padding(.bottom, liftedForProgress ? 10 : 7)
        .accessibilityHidden(true)
    }
  }

  /// A meta line ending with the scores («С2 · Э4 · осталось 24 мин   КП 8,0  IMDb 8,7»).
  /// `textFirst: false`: the text gives way, the scores stay whole (search: the original title matters less).
  /// `textFirst: true`: the text stays whole while it can; IMDb goes first, then Kinopoisk, and only a text too long
  /// for the line alone is cut (the cards and rows that say which episode is next).
  @ViewBuilder
  func trailingRatings(_ ratings: TitleRatings?, style: TitleRatingsStyle, size: CGFloat, spacing: CGFloat = 8,
                       textFirst: Bool = false) -> some View {
    if let ratings, !ratings.isEmpty {
      if textFirst {
        ViewThatFits(in: .horizontal) {
          HStack(spacing: spacing) {
            self.fixedSize(horizontal: true, vertical: false)
            TitleRatingsView(ratings, style: style, size: size)
          }
          if ratings.scores.count > 1, let primary = ratings.primaryOnly {
            HStack(spacing: spacing) {
              self.fixedSize(horizontal: true, vertical: false)
              TitleRatingsView(primary, style: style, size: size)
            }
          }
          self
        }
      } else {
        HStack(spacing: spacing) {
          self
          TitleRatingsView(ratings, style: style, size: size)
            .layoutPriority(1)
        }
      }
    } else {
      self
    }
  }
}

public extension Text {
  /// "<status>, <scores>" for a card's accessibility value; either part may be missing.
  static func cardValue(_ status: Text?, ratings: TitleRatings?) -> Text {
    let spoken = ratings?.spokenText().map { Text(verbatim: $0) }
    switch (status, spoken) {
    case let (status?, spoken?): return Text("\(status), \(spoken)")
    case let (status?, nil): return status
    case let (nil, spoken?): return spoken
    case (nil, nil): return Text(verbatim: "")
    }
  }
}
