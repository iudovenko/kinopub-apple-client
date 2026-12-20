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
@Observable
final class HistoryModel {

  private(set) var entries: [HistoryEntry] = []
  private(set) var isLoading = false
  private(set) var failed = false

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

/// Watch history of the user, newest first. Tapping a row opens the title inside the Profile stack.
struct HistoryView: View {

  @State private var model = HistoryModel()
  @Environment(\.appContext) private var appContext
  @Environment(ErrorHandler.self) private var errorHandler: ErrorHandler

  var body: some View {
    @Bindable var errorHandler = errorHandler
    List {
      // The whole entry is the id (item, episode and the time it was watched): rows keep their identity when the
      // list reloads with a new entry on top, which index ids did not.
      ForEach(model.entries, id: \.self) { entry in
        // Opens inside the Profile stack; the title page loads the item by id itself.
        NavigationLink(value: AppRoute.detailsById(entry.item.id)) { row(entry) }
      }
    }
    .hidesScrollBackground()
    .background(Color.KinoPub.background)
    .overlay {
      if model.isLoading && model.entries.isEmpty {
        ProgressView()
      } else if model.failed {
        VStack(spacing: 10) {
          Text("Error_Server").foregroundStyle(Color.KinoPub.subtitle)
          Button { Task { await model.load(content: appContext.contentService) } } label: {
            Text("Error_Retry").foregroundStyle(Color.black)
          }
            .buttonStyle(.borderedProminent)
            .tint(Color.white)
        }
      } else if model.entries.isEmpty {
        Text("History_Empty").foregroundStyle(Color.KinoPub.subtitle)
      }
    }
    .navigationTitle("History_Title")
    .refreshable { await model.load(content: appContext.contentService) }
    .task { await model.load(content: appContext.contentService) }
    .handleError(state: $errorHandler.state)
  }

  private func row(_ entry: HistoryEntry) -> some View {
    HStack(spacing: 12) {
      Color.KinoPub.skeleton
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
        if let number = entry.media?.number, let season = entry.media?.snumber {
          Text(EpisodeLabel.full(season: season, episode: number))
            .font(.subheadline)
            .foregroundStyle(Color.KinoPub.subtitle)
        }
        // The scores end the date line, if the history row carries them (no extra requests for History).
        let ratings = TitleRatings(kinopoisk: entry.item.kinopoiskRating, imdb: entry.item.imdbRating)
        if let date = lastSeen(entry) {
          Text(date, format: .dateTime.day().month().year().hour().minute())
            .font(.caption)
            .foregroundStyle(Color.KinoPub.subtitle)
            .trailingRatings(ratings, style: .inline, size: 12, textFirst: true)
        } else if !ratings.isEmpty {
          TitleRatingsView(ratings, style: .inline, size: 12)
        }
      }
      Spacer(minLength: 0)
    }
    .contentShape(Rectangle())
  }

  private func lastSeen(_ entry: HistoryEntry) -> Date? {
    entry.lastSeen.map { Date(timeIntervalSince1970: TimeInterval($0)) }
  }
}
