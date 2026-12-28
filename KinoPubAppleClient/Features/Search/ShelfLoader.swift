//
//  ShelfLoader.swift
//  KinoPubAppleClient
//

import SwiftUI
import KinoPubLogging
import KinoPubBackend
import KinoPubUI
import OSLog

/// Loading state shared by the Search / Discover screens.
enum LoadPhase: Equatable {
  case loading
  case loaded
  case failed
}

/// One `/v1/genres` request for the Search tab: the filter facets (`SearchModel`) and the genres shelf ask at the
/// same moment. A running request is joined, a result is kept for the session, a failure is not.
@MainActor
enum SharedGenres {
  private static var task: Task<[DiscoverGenre], Error>?

  static func fetch(using content: VideoContentService) async throws -> [DiscoverGenre] {
    if let task { return try await task.value }
    let task = Task {
      let genres = try await content.fetchGenres()
      // An empty list is a sick server: do not keep it for the whole session.
      if genres.isEmpty { throw URLError(.badServerResponse) }
      return genres
    }
    self.task = task
    do {
      return try await task.value
    } catch {
      if self.task == task { self.task = nil }
      throw error
    }
  }
}

/// Loads the content of one independent shelf. The backend is flaky, so it retries a few times and then gives up
/// quietly: a shelf is optional and must never break (or toast over) the screen it lives on.
@MainActor
@Observable
final class ShelfLoader<Value: Codable> {

  private(set) var value: Value?
  /// Every attempt failed (or answered with nothing) and there is nothing to show: the shelf offers Retry.
  private(set) var failed = false
  private var loaded = false
  /// A request is running (and there is nothing to show yet): the shelf shows a placeholder, not a hole.
  private(set) var isLoading = false
  private var loadedToken = 0
  private let snapshot: SnapshotCache<Value>?
  /// Younger than this, the saved answer is not asked for again (unless pull-to-refresh forces it).
  private let freshFor: TimeInterval
  private var savedAt: Date?

  /// `snapshot` keeps the last answer on disk: the shelf is full in the first frame, and a failing server leaves it
  /// as it was instead of empty.
  init(snapshot: SnapshotCache<Value>? = nil, freshFor: TimeInterval = 0) {
    self.snapshot = snapshot
    self.freshFor = freshFor
    if let saved = snapshot?.load(accountKey: RecoAccountEpoch.current()) {
      value = saved.value
      savedAt = saved.savedAt
    }
  }

  /// Loads once; again only when `token` changes (pull-to-refresh). `.task(id:)` re-runs on every appearance,
  /// so the token, not the call, decides whether to hit the network.
  func load(label: String, attempts: Int = 3, token: Int = 0, fetch: () async throws -> Value?) async {
    let force = token != loadedToken
    guard force || !loaded, !isLoading else { return }
    let perf = Perf.signposter.beginInterval("shelf.load", id: Perf.signposter.makeSignpostID(),
                                             "\(label, privacy: .public)")
    defer { Perf.signposter.endInterval("shelf.load", perf) }
    loadedToken = token
    if !force, value != nil, let savedAt, Date().timeIntervalSince(savedAt) < freshFor {
      loaded = true
      return
    }
    isLoading = true
    failed = false
    defer { isLoading = false }
    for attempt in 1...attempts {
      do {
        let fetched = try await fetch()
        // An empty answer is not an update: it must not erase a good shelf (or its snapshot on disk).
        if let collection = fetched as? any Collection, collection.isEmpty { throw URLError(.badServerResponse) }
        value = fetched
        loaded = true
        failed = false
        if let fetched, let snapshot {
          snapshot.save(fetched, accountKey: RecoAccountEpoch.current())
          savedAt = .now
        }
        return
      } catch {
        Logger.app.error("Shelf \(label, privacy: .public) attempt \(attempt, privacy: .public) failed: \(String(reflecting: error), privacy: .public)")
        if Task.isCancelled { return }
        try? await Task.sleep(for: .seconds(2))
        if Task.isCancelled { return }
      }
    }
    failed = value == nil
  }
}

/// Stands in for a shelf that is loading and has nothing saved: the feed never shows an empty hole.
struct ShelfPlaceholder: View {
  @Environment(\.screenInset) private var screenInset
  let identifier: String
  var height: CGFloat = 110

  var body: some View {
    RoundedRectangle(cornerRadius: 14, style: .continuous)
      .fill(.quaternary)
      .frame(height: height)
      .padding(.horizontal, screenInset)
      .padding(.bottom, 12)
      .accessibilityHidden(true)
      .accessibilityIdentifier(identifier)
  }
}

/// A shelf that failed to load: its header and a Retry button, small enough not to push the feed around.
struct ShelfRetryRow: View {
  @Environment(\.screenInset) private var screenInset
  @Environment(\.chromeMetrics) private var metrics
  let title: LocalizedStringKey
  let identifier: String
  let action: () -> Void

  var body: some View {
    // The shelf keeps its title; the card takes the place of its row.
    VStack(alignment: .leading, spacing: 10) {
      Text(title)
        .font(.system(size: metrics.shelfTitleSize, weight: .bold))
        .foregroundStyle(Color.KinoPub.text)
        .accessibilityAddTraits(.isHeader)
      InlineErrorCard(identifier: identifier, action: action)
    }
    .padding(.horizontal, screenInset)
    .padding(.bottom, 12)
  }
}

/// Hidden keeps the place in the layout, takes no focus and is gone for VoiceOver and UI tests (an opacity of 0 left
/// the button in the accessibility tree on a TV).
private struct ShownOrHidden: ViewModifier {
  let isShown: Bool

  func body(content: Content) -> some View {
    if isShown {
      content
    } else {
      content.hidden().disabled(true).accessibilityHidden(true)
    }
  }
}

/// The «Все ›» button: its style, VoiceOver, identifier, and hidden while its shelf has no focus (a TV).
private struct SeeAllButton: ViewModifier {
  let identifier: String?
  let isShown: Bool

  func body(content: Content) -> some View {
    content
      .seeAllButtonStyle()
      .accessibilityLabel(Text("Shelf_All"))
      .accessibilityHint(Text("Shelf_All_Hint"))
      .accessibilityIdentifier(identifier ?? "shelf.all")
      // Hidden, not removed: the row keeps its height and the title its place.
      .modifier(ShownOrHidden(isShown: isShown))
  }
}

/// Section header of every shelf: a bold 20 pt title, an optional "why" line, and «All ›» as a quiet white text
/// link that opens the full list. The title stays its own element (tests and VoiceOver find it by `titleIdentifier`).
struct ShelfHeader: View {
  let title: LocalizedStringKey
  var subtitle: Text?
  /// Where «All ›» leads: the full list of this shelf. Without it (and without `seeAllAction`) there is no button.
  var seeAll: AppRoute?
  /// «All ›» that does something else than pushing a screen (a bookmark folder on Home opens «Библиотека»).
  var seeAllAction: (() -> Void)?
  var seeAllIdentifier: String?
  var titleIdentifier: String?
  /// «Все 5 ›» when the full list's size is known.
  var count: Int?
  /// nil: the screen's margin.
  var inset: CGFloat?
  @Environment(\.screenInset) private var screenInset
  @Environment(\.chromeMetrics) private var metrics
  @Environment(\.pageFocus) private var pageFocus
  @Environment(\.shelfID) private var shelfID
  /// Controls on the right of the title row (the kind switch of the personal picks), before «All ›».
  var accessory: AnyView?
  /// Room on the right for a control floating over the row (Home's dice on an iPad).
  var trailingExtra: CGFloat = 0
  /// How far the shelf's cards run (a TV). When they end before «Все ›», nothing below leads up to it, so the whole
  /// title row takes the focus. A longer row needs no help: Up from the cards under «Все ›» reaches it.
  var cardsWidth: CGFloat?
  @State private var width: CGFloat = 0

  /// A TV offers «Все ›» only on the shelf in focus (`PageFocus`); elsewhere always.
  private var offersSeeAll: Bool { pageFocus?.allowsSeeAll(of: shelfID) ?? true }

  var body: some View {
    Group {
      if metrics.seeAllFollowsFocus, let cardsWidth, seeAll != nil || seeAllAction != nil, cardsWidth < width - 2 * (inset ?? screenInset) - Self.seeAllRoom {
        row.focusGroup()
      } else {
        row
      }
    }
    .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
  }

  /// About the width of «Все 10 ›» on a TV.
  private static let seeAllRoom: CGFloat = 130

  private var row: some View {
    HStack(alignment: .center, spacing: 12) {
      titles
      // A TV puts the shelf's own switch beside its name: at the far end it stood right against «Все ›», two «Все»
      // side by side.
      if metrics.seeAllFollowsFocus, let accessory { accessory.padding(.leading, 20) }
      Spacer(minLength: 0)
      if !metrics.seeAllFollowsFocus, let accessory { accessory }
      if let seeAll {
        NavigationLink(value: seeAll) { seeAllLabel }
          .modifier(SeeAllButton(identifier: seeAllIdentifier, isShown: offersSeeAll))
      } else if let seeAllAction {
        Button(action: seeAllAction) { seeAllLabel }
          .modifier(SeeAllButton(identifier: seeAllIdentifier, isShown: offersSeeAll))
      }
    }
    .frame(minHeight: 36)
    .padding(.horizontal, inset ?? screenInset)
    .padding(.trailing, trailingExtra)
  }

  private var seeAllLabel: some View {
    HStack(spacing: 4) {
      if let count { Text("Shelf_AllCount \(count)") } else { Text("Shelf_All") }
      Image(systemName: "chevron.right").imageScale(.small)
    }
    .font(.system(size: metrics.seeAllSize, weight: .semibold))
    // A TV's focused capsule is white and draws the label as on a light screen: there the text is semantic.
    .foregroundStyle(metrics.seeAllFollowsFocus ? Color.primary.opacity(0.7) : Color.white.opacity(0.7))
    .padding(.leading, 12)
    .frame(minHeight: 36)
    .contentShape(Rectangle().inset(by: -6))
    // In focus it still belongs to its shelf, which keeps showing it.
    .reportsShelfFocus()
  }

  private var titles: some View {
    VStack(alignment: .leading, spacing: 2) {
      Text(title)
        .font(.system(size: metrics.shelfTitleSize, weight: .bold))
        .lineLimit(1)
        .minimumScaleFactor(0.75)
        .foregroundStyle(Color.KinoPub.text)
        .accessibilityAddTraits(.isHeader)
        .accessibilityIdentifier(titleIdentifier ?? "")
      if let subtitle {
        subtitle
          .font(.subheadline)
          .foregroundStyle(Color.KinoPub.subtitle)
          .lineLimit(1)
      }
    }
  }
}
