//
//  CollectionCard.swift
//  KinoPubAppleClient
//

import SwiftUI
import KinoPubUI
import KinoPubBackend

/// Collection poster with the title on a material strip and the watchers / views counters.
struct CollectionCard: View {

  let collection: MediaCollection
  var isSkeleton: Bool = false
  @Environment(\.chromeMetrics) private var metrics

  var body: some View {
    if metrics.collectionCardWidth != nil { captioned } else { overlaid }
  }

  /// The cover (on a TV it lifts in focus) with the name under it.
  private var captioned: some View {
    VStack(alignment: .leading, spacing: metrics.posterStackSpacing) {
      Color.KinoPub.skeleton
        .aspectRatio(16.0 / 9.0, contentMode: .fit)
        .overlay { cover }
        .clipShape(RoundedRectangle(cornerRadius: metrics.posterCornerRadius, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: metrics.posterCornerRadius, style: .continuous))
        .artworkLift(cornerRadius: metrics.posterCornerRadius)
      VStack(alignment: .leading, spacing: 4) {
        Text(collection.title)
          .font(.system(size: metrics.cardTitleSize, weight: .semibold))
          .foregroundStyle(Color.KinoPub.text)
          .lineLimit(2)
          .multilineTextAlignment(.leading)
        CollectionCounters(collection: collection)
          .font(.system(size: metrics.posterSubtitleSize + 1, weight: .medium))
          .foregroundStyle(Color.KinoPub.subtitle)
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .skeleton(enabled: isSkeleton)
    .accessibilityElement(children: .combine)
  }

  private var cover: some View {
    CachedImage(url: URL(string: (metrics.usesBigPosters ? collection.artURL : collection.posterURL) ?? "")) { phase in
      switch phase {
      case .success(let image):
        image.resizable().scaledToFill()
      case .failure:
        Image(systemName: "rectangle.stack").font(.largeTitle).foregroundStyle(.secondary)
      default:
        Color.clear
      }
    }
  }

  private var overlaid: some View {
    Color.KinoPub.skeleton
      .aspectRatio(16.0 / 10.0, contentMode: .fit)
      .overlay { cover }
      .overlay(alignment: .bottom) {
        VStack(alignment: .leading, spacing: 2) {
          Text(collection.title)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Color.KinoPub.text)
            .lineLimit(2)
            .multilineTextAlignment(.leading)
          if let stats = statsLine {
            Text(stats)
              .font(.caption2)
              .foregroundStyle(Color.KinoPub.subtitle)
          }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(.ultraThinMaterial)
      }
      .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
      .overlay { RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5) }
      .contentShape(Rectangle())
      .skeleton(enabled: isSkeleton)
  }

  private var statsLine: String? { Self.stats(collection) }

  static func stats(_ collection: MediaCollection) -> String? {
    var parts: [String] = []
    if let watchers = collection.watchers, watchers > 0 { parts.append("\(watchers.compactCount) ◉") }
    if let views = collection.views, views > 0 { parts.append("\(views.compactCount) ▶") }
    return parts.isEmpty ? nil : parts.joined(separator: "  ")
  }
}

/// How many follow and watched a collection.
struct CollectionCounters: View {
  let collection: MediaCollection

  var body: some View {
    HStack(spacing: 14) {
      if let watchers = collection.watchers, watchers > 0 { Label(watchers.compactCount, systemImage: "person.2") }
      if let views = collection.views, views > 0 { Label(views.compactCount, systemImage: "eye") }
    }
    .labelStyle(.titleAndIcon)
    .lineLimit(1)
  }
}

/// A collection on the Discover shelf, as in the mockup: the cover on the left, the name and the counters on the
/// right, on a quiet card. (The API gives one cover per collection and no item count.)
struct CollectionRowCard: View {

  let collection: MediaCollection
  @Environment(\.chromeMetrics) private var metrics

  var body: some View {
    HStack(spacing: 12) {
      Color.KinoPub.skeleton
        .frame(width: 112, height: 72)
        .overlay {
          CachedImage(url: URL(string: collection.posterURL ?? "")) { phase in
            switch phase {
            case .success(let image): image.resizable().scaledToFill()
            case .failure: Image(systemName: "rectangle.stack").foregroundStyle(.secondary)
            default: Color.clear
            }
          }
        }
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
      VStack(alignment: .leading, spacing: 3) {
        Text(collection.title)
          .font(.system(size: metrics.posterTitleSize, weight: .semibold))
          .foregroundStyle(Color.KinoPub.text)
          .lineLimit(2)
          .multilineTextAlignment(.leading)
        if let stats = CollectionCard.stats(collection) {
          Text(stats)
            .font(.system(size: metrics.posterSubtitleSize))
            .foregroundStyle(Color.KinoPub.subtitle)
            .lineLimit(1)
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
    }
    .padding(14)
    .frame(height: 100)
    .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    .overlay { RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.white.opacity(0.08), lineWidth: 1) }
    .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
  }
}

extension Int {
  /// 1200 -> "1.2K"
  var compactCount: String {
    formatted(.number.notation(.compactName))
  }
}
