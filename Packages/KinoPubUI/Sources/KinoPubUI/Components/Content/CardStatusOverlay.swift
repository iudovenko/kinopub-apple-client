//
//  CardStatusOverlay.swift
//  KinoPubUI
//
//  The marks a poster carries (design C): a green ✓ top right when watched, a 3 pt progress line at the bottom,
//  "5 of 10" for a series, ↓ top left when downloaded. The screen root provides `watchStatus` once, so every
//  poster grid and shelf gets the marks without new parameters.
//

import SwiftUI
import KinoPubBackend

public extension EnvironmentValues {
  /// id → what is known about it on this device; nil (the default) draws no marks.
  @Entry var watchStatus: (Int) -> WatchStatus? = { _ in nil }
}

public struct CardStatusOverlay: View {
  let status: WatchStatus

  public init(status: WatchStatus) { self.status = status }

  public var body: some View {
    ZStack {
      if status.watched {
        Image(systemName: "checkmark")
          .font(.caption.weight(.heavy))
          .foregroundStyle(Color.black.opacity(0.85))
          .frame(width: 24, height: 24)
          .background(Color.KinoPub.accent, in: Circle())
          .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
          .padding(8)
          .accessibilityIdentifier("card.status.watched")
      }
      if status.downloaded {
        Image(systemName: "arrow.down")
          .font(.caption.weight(.bold))
          .foregroundStyle(.white)
          .frame(width: 24, height: 24)
          .background(Color.black.opacity(0.62), in: Circle())
          .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
          .padding(8)
          .accessibilityIdentifier("card.status.downloaded")
      }
      if let watched = status.episodesWatched, let total = status.episodesTotal {
        Text("Card_Status_Episodes \(watched) \(total)")
          .font(.caption2.weight(.semibold))
          .foregroundStyle(.white)
          .padding(.horizontal, 8)
          .padding(.vertical, 5)
          .background(.ultraThinMaterial.opacity(0.9), in: Capsule())
          .background(Color.black.opacity(0.45), in: Capsule())
          .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
          .padding(.trailing, 8)
          .padding(.bottom, 12)
          .accessibilityIdentifier("card.status.episodes")
      }
      if let progress = status.progress {
        GeometryReader { proxy in
          ZStack(alignment: .leading) {
            Rectangle().fill(Color.white.opacity(0.35))
            Rectangle().fill(Color.KinoPub.accent).frame(width: proxy.size.width * progress)
          }
          .frame(height: 3)
          .frame(maxHeight: .infinity, alignment: .bottom)
        }
        .accessibilityIdentifier("card.status.progress")
      }
    }
    .allowsHitTesting(false)
  }

  /// Read out after the title: "Watched", "Watched 40%", "5 of 10 episodes", "Downloaded".
  public static func accessibilityValue(_ status: WatchStatus) -> Text? {
    var parts: [Text] = []
    if status.watched { parts.append(Text("Card_Status_Watched")) }
    if let progress = status.progress { parts.append(Text("Card_Status_Progress \(Int((progress * 100).rounded()))")) }
    if let watched = status.episodesWatched, let total = status.episodesTotal {
      parts.append(Text("Card_Status_EpisodesSpoken \(watched) \(total)"))
    }
    if status.downloaded { parts.append(Text("Card_Status_Downloaded")) }
    guard var text = parts.first else { return nil }
    for part in parts.dropFirst() { text = text + Text(", ") + part }
    return text
  }
}

#Preview {
  Color.gray
    .aspectRatio(2.0 / 3.0, contentMode: .fit)
    .overlay { CardStatusOverlay(status: WatchStatus(watched: false, progress: 0.45, episodesWatched: 5, episodesTotal: 10, downloaded: true)) }
    .clipShape(RoundedRectangle(cornerRadius: 14))
    .frame(width: 170)
    .padding()
}
