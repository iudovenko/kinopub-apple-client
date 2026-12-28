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

  var body: some View {
    Color.KinoPub.skeleton
      .aspectRatio(16.0 / 10.0, contentMode: .fit)
      .overlay {
        CachedImage(url: URL(string: collection.posterURL ?? "")) { phase in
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
      // A TV lifts the whole card in focus (no platter around it); nothing elsewhere.
      .artworkLift(cornerRadius: 14)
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

/// A collection on the Discover shelf, as in the mockup: the cover on the left, the name and the counters on the
/// right, on a quiet card. (The API gives one cover per collection and no item count.)
struct CollectionRowCard: View {

  let collection: MediaCollection
  @Environment(\.chromeMetrics) private var metrics

  var body: some View {
    HStack(spacing: 12) {
      Color.KinoPub.skeleton
        .frame(width: metrics.collectionCoverSize?.width ?? 112, height: metrics.collectionCoverSize?.height ?? 72)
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
    .frame(height: metrics.collectionCardHeight ?? 100)
    .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    .overlay { RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.white.opacity(0.08), lineWidth: 1) }
    .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
  }
}

/// A collection on a TV's Обзор (`ChromeMetrics.collectionCaptionBelow`): the 16:9 cover, which lifts in focus, with
/// the name and «👁 12 тыс.» under it, as every card there.
struct CollectionCaptionCard: View {

  let collection: MediaCollection
  @Environment(\.chromeMetrics) private var metrics

  var body: some View {
    let shape = RoundedRectangle(cornerRadius: metrics.posterCornerRadius, style: .continuous)
    // The gap of a poster's caption: the cover grows into it in focus.
    VStack(alignment: .leading, spacing: metrics.posterStackSpacing) {
      Color.KinoPub.skeleton
        .overlay {
          CachedImage(url: URL(string: collection.posterURL ?? "")) { phase in
            switch phase {
            case .success(let image): image.resizable().scaledToFill()
            case .failure: Image(systemName: "rectangle.stack").font(.largeTitle).foregroundStyle(.secondary)
            default: Color.clear
            }
          }
        }
        .frame(width: metrics.collectionCoverSize?.width, height: metrics.collectionCoverSize?.height)
        .clipShape(shape)
        .contentShape(shape)
        .artworkLift(cornerRadius: metrics.posterCornerRadius)
      VStack(alignment: .leading, spacing: 4) {
        Text(collection.title)
          .font(.system(size: 26, weight: .semibold))
          .foregroundStyle(Color.KinoPub.text)
          .lineLimit(1)
        if let views = ViewCountText.text(collection.views) {
          Label { Text(verbatim: views) } icon: { Image(systemName: "eye") }
            .labelStyle(.titleAndIcon)
            .font(.system(size: 20, weight: .medium))
            .foregroundStyle(Color.KinoPub.subtitle)
            .lineLimit(1)
        }
      }
    }
    .frame(width: metrics.collectionCardWidth, height: metrics.collectionCardHeight, alignment: .topLeading)
    .accessibilityElement(children: .combine)
    .accessibilityIdentifier("collection.card")
  }
}

extension Int {
  /// 1200 -> "1.2K"
  var compactCount: String {
    formatted(.number.notation(.compactName))
  }
}
