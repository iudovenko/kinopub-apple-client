//
//  CardStatusOverlay.swift
//  KinoPubUI
//
//  The marks a poster carries: a green ✓ on a dark circle top right when watched and a 3 pt progress line at the
//  bottom; episodes watched and «downloaded» are only spoken (see `accessibilityValue`). The screen root provides `watchStatus` once, so every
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
          .font(.system(size: 11, weight: .bold))
          .foregroundStyle(Color.KinoPub.accent)
          .frame(width: 22, height: 22)
          .background(Color(red: 11 / 255, green: 11 / 255, blue: 13 / 255).opacity(0.72), in: Circle())
          .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
          .padding(6)
          .accessibilityIdentifier("card.status.watched")
      }
      if let progress = status.progress {
        GeometryReader { proxy in
          ZStack(alignment: .leading) {
            Rectangle().fill(Color.white.opacity(0.35))
            Rectangle().fill(Color.KinoPub.accent).frame(width: proxy.size.width * progress)
          }
          .frame(height: 4)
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
