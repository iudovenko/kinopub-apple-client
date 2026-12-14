//
//  MediaItemHeaderView.swift
//  KinoPubAppleClient
//
//  Created by Kirill Kunst on 28.07.2023.
//

import Foundation
import SwiftUI
import KinoPubUI
import KinoPubBackend

/// Portrait poster of the title page.
struct MediaItemPosterView: View {

  var mediaItem: MediaItem
  var isSkeleton: Bool

  var body: some View {
    Color.KinoPub.skeleton
      .aspectRatio(2.0 / 3.0, contentMode: .fit)
      .overlay {
        CachedImage(url: URL(string: mediaItem.posters.big), transaction: Transaction(animation: .easeIn(duration: 0.25))) { phase in
          switch phase {
          case .success(let image):
            image.resizable().scaledToFill()
          default:
            Color.clear
          }
        }
      }
      .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
      .overlay(
        RoundedRectangle(cornerRadius: 18, style: .continuous)
          .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5)
      )
      .shadow(color: .black.opacity(0.25), radius: 16, y: 8)
      .accessibilityHidden(true)
      .skeleton(enabled: isSkeleton)
  }
}

/// Wide backdrop at the top of the title page, fading into the page background (Apple TV style).
/// Uses the wide poster when the item has one, otherwise a blurred portrait poster so the hero never stays empty.
struct MediaItemBackdropView: View {

  var mediaItem: MediaItem
  var height: CGFloat

  private var wideURL: URL? {
    guard let wide = mediaItem.posters.wide, !wide.isEmpty else { return nil }
    return URL(string: wide)
  }

  /// `true` when a real wide image exists (compact layouts show the portrait poster instead of a blurred one).
  static func hasWideImage(_ item: MediaItem) -> Bool {
    item.posters.wide?.isEmpty == false
  }

  var body: some View {
    Color.KinoPub.background
      .frame(height: height)
      .frame(maxWidth: .infinity)
      .overlay {
        CachedImage(url: wideURL ?? URL(string: mediaItem.posters.big),
                   transaction: Transaction(animation: .easeIn(duration: 0.3))) { phase in
          if case .success(let image) = phase {
            if wideURL != nil {
              image.resizable().scaledToFill()
            } else {
              image.resizable().scaledToFill()
                .blur(radius: 40, opaque: true)
                .opacity(0.6)
            }
          } else {
            Color.KinoPub.skeleton.opacity(0.4)
          }
        }
      }
      .overlay {
        LinearGradient(stops: [.init(color: Color.KinoPub.background.opacity(0), location: 0.35),
                               .init(color: Color.KinoPub.background, location: 1)],
                       startPoint: .top, endPoint: .bottom)
      }
      .clipped()
      .accessibilityHidden(true)
  }
}

struct MediaItemHeaderView_Previews: PreviewProvider {
  static var previews: some View {
    VStack {
      MediaItemBackdropView(mediaItem: MediaItem.mock(), height: 300)
      MediaItemPosterView(mediaItem: MediaItem.mock(), isSkeleton: true)
        .frame(width: 240)
    }
  }
}
