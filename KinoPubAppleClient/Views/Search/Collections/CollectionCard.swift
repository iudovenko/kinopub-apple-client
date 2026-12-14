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
      .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5))
      .contentShape(Rectangle())
      .skeleton(enabled: isSkeleton)
  }

  private var statsLine: String? {
    var parts: [String] = []
    if let watchers = collection.watchers, watchers > 0 { parts.append("\(watchers.compactCount) ◉") }
    if let views = collection.views, views > 0 { parts.append("\(views.compactCount) ▶") }
    return parts.isEmpty ? nil : parts.joined(separator: "  ")
  }
}

extension Int {
  /// 1200 -> "1.2K"
  var compactCount: String {
    formatted(.number.notation(.compactName))
  }
}
