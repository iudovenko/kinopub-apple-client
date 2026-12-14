//
//  SeasonalHeroView.swift
//  KinoPubAppleClient
//

import SwiftUI
import KinoPubUI
import KinoPubBackend

/// The first thing on the Discover tab: a wide card for the collection of the season (or the most watched one),
/// so the tab shows at a glance that there is something to browse.
struct SeasonalHeroView: View {

  let collection: MediaCollection
  let theme: SeasonalTheme?
  @Environment(\.horizontalSizeClass) private var sizeClass

  private var kicker: LocalizedStringKey {
    switch theme {
    case .newYear: "Hero_NewYear"
    case .valentine: "Hero_Valentine"
    case .halloween: "Hero_Halloween"
    case nil: "Hero_Weekly"
    }
  }

  var body: some View {
    NavigationLink(value: AppRoute.collection(collection)) {
      Color.KinoPub.skeleton
        .aspectRatio(sizeClass == .compact ? 16.0 / 9.0 : 21.0 / 8.0, contentMode: .fit)
        .overlay {
          CachedImage(url: URL(string: collection.posters?.big ?? collection.posterURL ?? "")) { phase in
            if case .success(let image) = phase {
              image.resizable().scaledToFill()
            } else {
              Image(systemName: "rectangle.stack").font(.system(size: 44)).foregroundStyle(.secondary)
            }
          }
        }
        .overlay(alignment: .bottomLeading) {
          LinearGradient(colors: [.clear, .black.opacity(0.78)], startPoint: .top, endPoint: .bottom)
            .overlay(alignment: .bottomLeading) {
              VStack(alignment: .leading, spacing: 4) {
                Text(kicker)
                  .font(.caption.weight(.bold))
                  .textCase(.uppercase)
                  .foregroundStyle(Color.KinoPub.accent)
                Text(collection.title)
                  .font(.title2.weight(.bold))
                  .foregroundStyle(.white)
                  .lineLimit(2)
                  .multilineTextAlignment(.leading)
              }
              .padding(16)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .padding(.horizontal, 16)
    }
    .buttonStyle(.plain)
    .accessibilityElement(children: .combine)
    .accessibilityIdentifier("discover.hero")
  }
}
