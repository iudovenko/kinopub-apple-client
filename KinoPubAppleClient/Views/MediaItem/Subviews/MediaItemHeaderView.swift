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

/// Poster with the primary actions underneath (watch / seasons, trailer).
struct MediaItemHeaderView: View {

  public enum HeaderSize: Double, RawRepresentable {
    case standard = 1.0
    case reduced = 0.5
  }

  public var headerSize: HeaderSize
  public var mediaItem: MediaItem
  public var linkProvider: NavigationLinkProvider
  public var isSkeleton: Bool

  public init(size: HeaderSize = .standard,
              mediaItem: MediaItem,
              linkProvider: NavigationLinkProvider,
              isSkeleton: Bool) {
    self.headerSize = size
    self.mediaItem = mediaItem
    self.isSkeleton = isSkeleton
    self.linkProvider = linkProvider
  }

  var body: some View {
    VStack(spacing: 20) {
      poster
      actions
    }
    .frame(maxWidth: 320 * headerSize.rawValue.clamped(to: 0.75...1.0))
  }

  var poster: some View {
    Color.KinoPub.skeleton
      .aspectRatio(2.0 / 3.0, contentMode: .fit)
      .overlay {
        AsyncImage(url: URL(string: mediaItem.posters.big), transaction: Transaction(animation: .easeIn(duration: 0.25))) { phase in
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
      .skeleton(enabled: isSkeleton, size: CGSize(width: 240, height: 360))
  }

  var actions: some View {
    VStack(spacing: 12) {
      if let seasons = mediaItem.seasons, !seasons.isEmpty {
        NavigationLink(value: linkProvider.seasons(for: seasons)) {
          Label("Seasons", systemImage: "list.and.film")
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderedProminent)
        .tint(Color.KinoPub.accent)
        .disabled(isSkeleton)
      } else {
        NavigationLink(value: linkProvider.player(for: mediaItem)) {
          Label("Watch", systemImage: "play.fill")
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderedProminent)
        .tint(Color.KinoPub.accent)
        .disabled(isSkeleton)
      }
      NavigationLink(value: linkProvider.trailerPlayer(for: mediaItem)) {
        Label("Trailer", systemImage: "film")
          .frame(maxWidth: .infinity)
      }
      .buttonStyle(.bordered)
      .tint(Color.KinoPub.text)
      .disabled(isSkeleton)
    }
    .font(.headline)
    .controlSize(.large)
  }
}

private extension Double {
  func clamped(to range: ClosedRange<Double>) -> Double { min(max(self, range.lowerBound), range.upperBound) }
}

struct MediaItemHeaderView_Previews: PreviewProvider {
  static var previews: some View {
    MediaItemHeaderView(size: .standard,
                        mediaItem: MediaItem.mock(),
                        linkProvider: MainRoutesLinkProvider(),
                        isSkeleton: true)
  }
}
