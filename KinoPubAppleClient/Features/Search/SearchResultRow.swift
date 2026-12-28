//
//  SearchResultRow.swift
//  KinoPubAppleClient
//

import SwiftUI
import KinoPubUI
import KinoPubBackend

/// Search result in the Kinopoisk style: poster, localized and original title, year, countries and genres,
/// Kinopoisk and IMDb scores.
struct SearchResultRow: View {

  let item: MediaItem
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize
  @ScaledMetric(relativeTo: .body) private var posterWidth: CGFloat = 70

  private var isSkeleton: Bool { item.skeleton ?? false }

  var body: some View {
    // At accessibility text sizes the poster goes above the text instead of squeezing it.
    let layout = dynamicTypeSize.isAccessibilitySize
      ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
      : AnyLayout(HStackLayout(alignment: .top, spacing: 14))
    layout {
      poster
      VStack(alignment: .leading, spacing: 4) {
        Text(item.localizedTitle)
          .font(.headline)
          .foregroundStyle(Color.KinoPub.text)
          .lineLimit(2)
        // «Original, 2019   КП 8,0  IMDb 8,7»: the scores end the line (the mockup's variant (а)).
        let ratings = isSkeleton ? nil : TitleRatings(item)
        if let original = originalLine {
          Text(original)
            .font(.subheadline)
            .foregroundStyle(Color.KinoPub.subtitle)
            .lineLimit(1)
            .trailingRatings(ratings, style: .inline, size: 13)
        } else if let ratings, !ratings.isEmpty {
          TitleRatingsView(ratings, style: .inline, size: 13)
        }
        if let details = detailsLine {
          Text(details)
            .font(.caption)
            .foregroundStyle(Color.KinoPub.subtitle)
            .lineLimit(2)
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
    }
    .padding(.vertical, 4)
    .contentShape(Rectangle())
    .accessibilityElement(children: .combine)
    .accessibilityValue(Text.cardValue(nil, ratings: isSkeleton ? nil : TitleRatings(item)))
    .skeleton(enabled: isSkeleton)
  }

  private var poster: some View {
    Color.KinoPub.skeleton
      .frame(width: posterWidth, height: posterWidth * 1.5)
      .overlay {
        CachedImage(url: URL(string: item.posters.small)) { phase in
          switch phase {
          case .success(let image):
            image.resizable().scaledToFill()
          case .failure:
            Image(systemName: "film").foregroundStyle(.secondary)
          default:
            Color.clear
          }
        }
      }
      .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
      .overlay { RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5) }
      .artworkLift(cornerRadius: 8)
  }

  /// "Original title, 2023" (the year alone when the title is not translated).
  private var originalLine: String? {
    let hasOriginal = item.title.contains("/")
    let parts = [hasOriginal ? item.originalTitle : nil, item.year > 0 ? String(item.year) : nil].compactMap { $0 }
    return parts.isEmpty ? nil : parts.joined(separator: ", ")
  }

  /// "USA, France · Drama, Thriller"
  private var detailsLine: String? {
    let countries = item.countries.map(\.title).prefix(2).joined(separator: ", ")
    let genres = item.genres.compactMap(\.title).prefix(3).joined(separator: ", ")
    let line = [countries, genres].filter { !$0.isEmpty }.joined(separator: " · ")
    return line.isEmpty ? nil : line
  }
}
