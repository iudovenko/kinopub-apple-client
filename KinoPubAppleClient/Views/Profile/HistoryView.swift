//
//  HistoryView.swift
//  KinoPubAppleClient
//

import SwiftUI
import KinoPubUI
import KinoPubBackend
import KinoPubLogging
import OSLog

@MainActor
final class HistoryModel: ObservableObject {

  @Published private(set) var entries: [HistoryEntry] = []
  @Published private(set) var isLoading = false
  @Published private(set) var failed = false

  func load(content: VideoContentService) async {
    isLoading = true
    failed = false
    defer { isLoading = false }
    do {
      entries = try await content.fetchHistory()
    } catch {
      Logger.app.error("History load failed: \(String(reflecting: error), privacy: .public)")
      failed = entries.isEmpty
    }
  }
}

/// Watch history of the user, newest first. Tapping a row opens the title on the main tab.
struct HistoryView: View {

  @StateObject private var model = HistoryModel()
  @Environment(\.appContext) private var appContext
  @EnvironmentObject private var navigationState: NavigationState
  @EnvironmentObject private var errorHandler: ErrorHandler

  var body: some View {
    List {
      ForEach(model.entries.indices, id: \.self) { index in
        let entry = model.entries[index]
        Button { Task { await open(entry) } } label: { row(entry) }
          .buttonStyle(.plain)
      }
    }
    .scrollContentBackground(.hidden)
    .background(Color.KinoPub.background)
    .overlay {
      if model.isLoading && model.entries.isEmpty {
        ProgressView()
      } else if model.failed {
        VStack(spacing: 10) {
          Text("Error_Server").foregroundStyle(Color.KinoPub.subtitle)
          Button("Error_Retry") { Task { await model.load(content: appContext.contentService) } }
            .buttonStyle(.borderedProminent)
            .tint(Color.KinoPub.accent)
        }
      } else if model.entries.isEmpty {
        Text("History_Empty").foregroundStyle(Color.KinoPub.subtitle)
      }
    }
    .navigationTitle("History_Title")
    .refreshable { await model.load(content: appContext.contentService) }
    .task { await model.load(content: appContext.contentService) }
  }

  private func row(_ entry: HistoryEntry) -> some View {
    HStack(spacing: 12) {
      Color(uiColor: .secondarySystemFill)
        .frame(width: 128, height: 72)
        .overlay {
          CachedImage(url: URL(string: entry.media?.thumbnail ?? entry.item.posters?.wide ?? entry.item.posters?.medium ?? "")) { phase in
            if case .success(let image) = phase {
              image.resizable().scaledToFill()
            } else {
              Image(systemName: "play.rectangle").foregroundStyle(.secondary)
            }
          }
        }
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
      VStack(alignment: .leading, spacing: 4) {
        Text((entry.item.title ?? "").components(separatedBy: " / ")[0])
          .font(.headline)
          .foregroundStyle(Color.KinoPub.text)
          .lineLimit(2)
        if let label = episodeLabel(entry) {
          Text(label).font(.subheadline).foregroundStyle(Color.KinoPub.subtitle)
        }
        if let date = lastSeen(entry) {
          Text(date, format: .dateTime.day().month().year().hour().minute())
            .font(.caption)
            .foregroundStyle(Color.KinoPub.subtitle)
        }
      }
      Spacer(minLength: 0)
    }
    .contentShape(Rectangle())
  }

  private func episodeLabel(_ entry: HistoryEntry) -> String? {
    guard let number = entry.media?.number, let season = entry.media?.snumber else { return nil }
    return String(localized: "Downloads_SeasonEpisode \(season) \(number)")
  }

  private func lastSeen(_ entry: HistoryEntry) -> Date? {
    entry.lastSeen.map { Date(timeIntervalSince1970: TimeInterval($0)) }
  }

  private func open(_ entry: HistoryEntry) async {
    do {
      let details = try await appContext.contentService.fetchDetails(for: String(entry.item.id))
      navigationState.mainRoutes = [.details(details.item)]
      navigationState.selectedTab = .main
    } catch {
      errorHandler.setError(error, retry: { Task { await open(entry) } })
    }
  }
}
