//
//  ContentItemRatingView.swift
//
//
//  Created by Kirill Kunst on 22.07.2023.
//

import Foundation
import SwiftUI

/// Compact rating badge shown over a poster. Scores that are missing or zero are hidden.
public struct ContentItemRatingView: View {

  var imdbScore: Double?
  var kinopoiskScore: Double?

  public init(imdbScore: Double?, kinopoiskScore: Double?) {
    self.imdbScore = imdbScore
    self.kinopoiskScore = kinopoiskScore
  }

  public var body: some View {
    // Both scores when there is room (iPad), otherwise just the first available one.
    ViewThatFits(in: .horizontal) {
      HStack(spacing: 4) {
        if let kinopoiskBadge { kinopoiskBadge }
        if let imdbBadge { imdbBadge }
      }
      HStack(spacing: 4) {
        if let kinopoiskBadge { kinopoiskBadge } else if let imdbBadge { imdbBadge }
      }
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(Text(verbatim: accessibilityText))
  }

  private var kinopoiskBadge: ScoreBadge? {
    guard let kinopoiskScore, kinopoiskScore > 0 else { return nil }
    return ScoreBadge(label: "КП", labelColor: .orange, score: kinopoiskScore.scoreFormatted)
  }

  private var imdbBadge: ScoreBadge? {
    guard let imdbScore, imdbScore > 0 else { return nil }
    return ScoreBadge(label: "IMDb", labelColor: .yellow, score: imdbScore.scoreFormatted)
  }

  var accessibilityText: String {
    [imdbScore.flatMap { $0 > 0 ? "IMDb \($0.scoreFormatted)" : nil },
     kinopoiskScore.flatMap { $0 > 0 ? "Kinopoisk \($0.scoreFormatted)" : nil }]
      .compactMap { $0 }
      .joined(separator: ", ")
  }

}

private struct ScoreBadge: View {
  let label: String
  let labelColor: Color
  let score: String

  var body: some View {
    HStack(spacing: 4) {
      Text(label)
        .font(.system(size: 9, weight: .heavy))
        .foregroundStyle(labelColor)
      Text(score)
        .font(.caption.weight(.semibold))
        .foregroundStyle(.white)
    }
    .padding(.horizontal, 7)
    .padding(.vertical, 4)
    // Sits on top of a poster, not on a themed surface: always dark with light text so it stays readable on white artwork.
    .background(.black.opacity(0.6), in: Capsule())
    .background(.ultraThinMaterial, in: Capsule())
  }
}

#Preview {
  ContentItemRatingView(imdbScore: 5.0, kinopoiskScore: 7.5)
    .padding()
}
