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
    let task = Task { try await content.fetchGenres() }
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
final class ShelfLoader<Value>: ObservableObject {

  @Published private(set) var value: Value?
  private var loaded = false
  private var isLoading = false
  private var loadedToken = 0

  /// Loads once; again only when `token` changes (pull-to-refresh). `.task(id:)` re-runs on every appearance,
  /// so the token, not the call, decides whether to hit the network.
  func load(label: String, attempts: Int = 3, token: Int = 0, fetch: () async throws -> Value?) async {
    let force = token != loadedToken
    guard force || !loaded, !isLoading else { return }
    loadedToken = token
    isLoading = true
    defer { isLoading = false }
    for attempt in 1...attempts {
      do {
        value = try await fetch()
        loaded = true
        return
      } catch {
        Logger.app.error("Shelf \(label, privacy: .public) attempt \(attempt, privacy: .public) failed: \(String(reflecting: error), privacy: .public)")
        if Task.isCancelled { return }
        try? await Task.sleep(nanoseconds: 2_000_000_000)
        if Task.isCancelled { return }
      }
    }
  }
}

/// Section header used by the Discover shelves, with an optional "why" line under the title.
struct ShelfHeader: View {
  let title: LocalizedStringKey
  var subtitle: Text?

  var body: some View {
    VStack(alignment: .leading, spacing: 2) {
      Text(title)
        .font(.title3.weight(.semibold))
        .foregroundStyle(Color.KinoPub.text)
        .accessibilityAddTraits(.isHeader)
      if let subtitle {
        subtitle
          .font(.subheadline)
          .foregroundStyle(Color.KinoPub.subtitle)
          .lineLimit(1)
      }
    }
    .padding(.horizontal, 16)
  }
}
