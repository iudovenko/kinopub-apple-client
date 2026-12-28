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
  var cornerRadius: CGFloat = 18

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
      .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
      .overlay(
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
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

  /// The wide image, else the portrait poster.
  static func imageURL(_ item: MediaItem) -> URL? {
    URL(string: item.posters.wide.flatMap { $0.isEmpty ? nil : $0 } ?? item.posters.big)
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

/// iPad: the frame of the title, dimmed, behind the top of the page; it fades into black downwards and towards the
/// text on the left.
struct MediaItemAmbientBackdrop: View {

  var mediaItem: MediaItem
  var height: CGFloat

  var body: some View {
    Color.KinoPub.background
      .frame(height: height)
      .frame(maxWidth: .infinity)
      .overlay {
        CachedImage(url: URL(string: mediaItem.posters.wide.flatMap { $0.isEmpty ? nil : $0 } ?? mediaItem.posters.big),
                   transaction: Transaction(animation: .easeIn(duration: 0.4))) { phase in
          if case .success(let image) = phase {
            if MediaItemBackdropView.hasWideImage(mediaItem) {
              image.resizable().scaledToFill()
            } else {
              image.resizable().scaledToFill().blur(radius: 40, opaque: true)
            }
          } else {
            Color.clear
          }
        }
        .opacity(0.4)
      }
      .overlay {
        LinearGradient(stops: [.init(color: Color.KinoPub.background.opacity(0.75), location: 0),
                               .init(color: Color.KinoPub.background.opacity(0.1), location: 0.6)],
                       startPoint: .leading, endPoint: .trailing)
      }
      .overlay {
        // 35 % at the top to the full black at the bottom: a bright frame (faces, daylight) stays under ~30 %
        // brightness behind the text and the facts card, as in the mockup.
        LinearGradient(stops: [.init(color: Color.KinoPub.background.opacity(0.35), location: 0),
                               .init(color: Color.KinoPub.background.opacity(0.75), location: 0.6),
                               .init(color: Color.KinoPub.background, location: 1)],
                       startPoint: .top, endPoint: .bottom)
      }
      .clipped()
      .allowsHitTesting(false)
      .accessibilityHidden(true)
  }
}

#Preview {
  VStack {
    MediaItemBackdropView(mediaItem: MediaItem.mock(), height: 300)
    MediaItemPosterView(mediaItem: MediaItem.mock(), isSkeleton: true)
      .frame(width: 240)
  }
}
