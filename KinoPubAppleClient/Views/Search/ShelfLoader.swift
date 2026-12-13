//
//  ShelfLoader.swift
//  KinoPubAppleClient
//

import SwiftUI
import KinoPubLogging
import OSLog

/// Loading state shared by the Search / Discover screens.
enum LoadPhase: Equatable {
  case loading
  case loaded
  case failed
}

/// Loads the content of one independent shelf. The backend is flaky, so it retries a few times and then gives up
/// quietly: a shelf is optional and must never break (or toast over) the screen it lives on.
@MainActor
final class ShelfLoader<Value>: ObservableObject {

  @Published private(set) var value: Value?
  private var loaded = false
  private var isLoading = false

  func load(label: String, attempts: Int = 3, force: Bool = false, fetch: () async throws -> Value?) async {
    guard force || !loaded, !isLoading else { return }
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

/// Section header used by the Discover shelves.
struct ShelfHeader: View {
  let title: LocalizedStringKey

  var body: some View {
    Text(title)
      .font(.title3.weight(.semibold))
      .foregroundStyle(Color.KinoPub.text)
      .padding(.horizontal, 16)
  }
}
