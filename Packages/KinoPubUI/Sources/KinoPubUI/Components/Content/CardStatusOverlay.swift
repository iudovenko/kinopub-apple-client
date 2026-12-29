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

/// Where the marks come from (the app's store). Read inside a view's body, so an `@Observable` source keeps the
/// marks live.
@MainActor
public protocol WatchStatusSource: AnyObject {
  func status(for id: Int) -> WatchStatus?
}

/// The poster marks of a subtree: a source plus how to show it. Equal when the source object and the flags are the
/// same, so a root re-render does not redraw every poster (an environment closure never compares equal).
public struct WatchStatusMarks: Equatable {
  private let source: WatchStatusSource?
  private let sourceID: ObjectIdentifier?
  private var hidesWatched = false

  public init(_ source: WatchStatusSource) {
    self.source = source
    self.sourceID = ObjectIdentifier(source)
  }

  private init() {
    source = nil
    sourceID = nil
  }

  /// No marks (the default, and «Метки на постерах» off).
  public static let none = WatchStatusMarks()

  /// The same marks without ✓ (the «Новые серии» shelf: every card there has something new).
  public func hidingWatched() -> WatchStatusMarks {
    var copy = self
    copy.hidesWatched = true
    return copy
  }

  @MainActor
  public func status(for id: Int) -> WatchStatus? {
    guard var status = source?.status(for: id) else { return nil }
    if hidesWatched {
      status.watched = false
      if status.isEmpty { return nil }
    }
    return status
  }

  public static func == (lhs: WatchStatusMarks, rhs: WatchStatusMarks) -> Bool {
    lhs.sourceID == rhs.sourceID && lhs.hidesWatched == rhs.hidesWatched
  }
}

public extension EnvironmentValues {
  /// What is known on this device about the titles below; `.none` (the default) draws no marks.
  @Entry var watchStatus: WatchStatusMarks = .none
}

public struct CardStatusOverlay: View {
  let status: WatchStatus
  /// A TV's marks are bigger (`posterMarkHeight`); nil keeps the 22 pt circle.
  @Environment(\.chromeMetrics) private var metrics

  public init(status: WatchStatus) { self.status = status }

  public var body: some View {
    ZStack {
      if status.watched {
        let size = metrics.posterMarkHeight ?? 22
        Image(systemName: "checkmark")
          .font(.system(size: size / 2, weight: .bold))
          .foregroundStyle(Color.KinoPub.accent)
          .frame(width: size, height: size)
          .background(Color(red: 11 / 255, green: 11 / 255, blue: 13 / 255).opacity(0.72), in: Circle())
          .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
          .padding(metrics.posterMarkInset)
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
