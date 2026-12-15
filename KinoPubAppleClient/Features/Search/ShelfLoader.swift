//
//  ShelfLoader.swift
//  KinoPubAppleClient
//

import SwiftUI
import KinoPubLogging
import KinoPubBackend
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
        try? await Task.sleep(nanoseconds: 2_000_000_000)
        if Task.isCancelled { return }
      }
    }
    failed = value == nil
  }
}

/// Stands in for a shelf that is loading and has nothing saved: the feed never shows an empty hole.
struct ShelfPlaceholder: View {
  let identifier: String
  var height: CGFloat = 110

  var body: some View {
    RoundedRectangle(cornerRadius: 14, style: .continuous)
      .fill(.quaternary)
      .frame(height: height)
      .padding(.horizontal, 16)
      .padding(.bottom, 12)
      .accessibilityHidden(true)
      .accessibilityIdentifier(identifier)
  }
}

/// A shelf that failed to load: its header and a Retry button, small enough not to push the feed around.
struct ShelfRetryRow: View {
  let title: LocalizedStringKey
  let identifier: String
  let action: () -> Void

  var body: some View {
    HStack {
      Text(title)
        .font(.title3.weight(.semibold))
        .foregroundStyle(Color.KinoPub.text)
        .accessibilityAddTraits(.isHeader)
      Spacer()
      Button(action: action) {
        Label("Error_Retry", systemImage: "arrow.clockwise")
      }
      .buttonStyle(.bordered)
      .tint(Color.KinoPub.accent)
      .accessibilityIdentifier("\(identifier).retry")
    }
    .padding(.horizontal, 16)
    .padding(.bottom, 12)
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier(identifier)
  }
}

/// Section header of every shelf (design C): a heavy title, an optional "why" line, and «All ›» as a bordered pill
/// that opens the full list. The title stays its own element (tests and VoiceOver find it by `titleIdentifier`).
struct ShelfHeader: View {
  let title: LocalizedStringKey
  var subtitle: Text?
  /// Where «All ›» leads: the full list of this shelf. Without it there is no button.
  var seeAll: AppRoute?
  var seeAllIdentifier: String?
  var titleIdentifier: String?

  var body: some View {
    HStack(alignment: .center, spacing: 12) {
      titles
      Spacer(minLength: 0)
      if let seeAll {
        NavigationLink(value: seeAll) {
          HStack(spacing: 4) {
            Text("Shelf_All")
            Image(systemName: "chevron.right").imageScale(.small)
          }
          .font(.subheadline.weight(.bold))
          .foregroundStyle(Color.KinoPub.accent)
          .padding(.horizontal, 16)
          .frame(minHeight: 44)
          .overlay(Capsule().strokeBorder(Color.primary.opacity(0.14), lineWidth: 1.5))
          .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Shelf_All"))
        .accessibilityHint(Text("Shelf_All_Hint"))
        .accessibilityIdentifier(seeAllIdentifier ?? "shelf.all")
      }
    }
    .frame(minHeight: 48)
    .padding(.horizontal, 16)
  }

  private var titles: some View {
    VStack(alignment: .leading, spacing: 2) {
      Text(title)
        .font(.system(.title2, weight: .heavy))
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
