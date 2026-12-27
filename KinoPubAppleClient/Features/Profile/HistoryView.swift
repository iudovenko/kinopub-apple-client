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
  @Environment(\.chromeMetrics) private var metrics
  @Environment(\.screenInset) private var screenInset

  var body: some View {
    @Bindable var errorHandler = errorHandler
    Group {
      if metrics.showsWalls { wall } else { list }
    }
    .overlay {
      if model.isLoading && model.entries.isEmpty {
        ProgressView()
      } else if model.failed {
        ErrorStateView(identifier: "history.error") { Task { await model.load(content: appContext.contentService) } }
      } else if model.entries.isEmpty {
        Text("History_Empty").foregroundStyle(Color.KinoPub.subtitle)
      }
    }
    .navigationTitle("History_Title")
    .pageRefreshable { await model.load(content: appContext.contentService) }
    .task { await model.load(content: appContext.contentService) }
    .handleError(state: $errorHandler.state)
  }

  /// The frames of what was watched, the latest first.
  private var wall: some View {
    WallPage(title: Text("History_Title"), firstArt: model.entries.first.flatMap(Self.frame),
             art: model.entries.lazy.compactMap { PageArt($0.item.posters) }.first { !$0.isPoster },
             hasArt: !model.entries.isEmpty) {
      EmptyView()
    } content: {
      LazyVGrid(columns: [GridItem(.adaptive(minimum: metrics.wideGridMinimum ?? 400), spacing: metrics.cardSpacing, alignment: .top)],
                spacing: max(metrics.shelfSpacing, 20)) {
        ForEach(model.entries, id: \.self) { entry in
          NavigationLink(value: AppRoute.detailsById(entry.item.id)) {
            HistoryCard(title: Self.title(entry), episode: Self.episode(entry), date: lastSeen(entry), frame: Self.frame(entry))
          }
          .cardButtonStyle()
          .opensTitle(entry.item.id)
          .accessibilityIdentifier("history.card")
        }
      }
      .padding(.horizontal, screenInset)
      .padding(.top, metrics.cardFocusRoom)
    }
  }

  private var list: some View {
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
  }

  private func row(_ entry: HistoryEntry) -> some View {
    HStack(spacing: 12) {
      Color.KinoPub.skeleton
        .frame(width: 128, height: 72)
        .overlay {
          CachedImage(url: Self.frame(entry)) { phase in
            if case .success(let image) = phase {
              image.resizable().scaledToFill()
            } else {
              Image(systemName: "play.rectangle").foregroundStyle(.secondary)
            }
          }
        }
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
      VStack(alignment: .leading, spacing: 4) {
        Text(verbatim: Self.title(entry))
          .font(.headline)
          .foregroundStyle(Color.KinoPub.text)
          .lineLimit(2)
        if let episode = Self.episode(entry) {
          Text(verbatim: episode)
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
  private static func frame(_ entry: HistoryEntry) -> URL? {
    URL(string: entry.media?.thumbnail ?? entry.item.posters?.wide ?? entry.item.posters?.medium ?? "")
  }

  private static func title(_ entry: HistoryEntry) -> String {
    (entry.item.title ?? "").components(separatedBy: " / ")[0]
  }

  private static func episode(_ entry: HistoryEntry) -> String? {
    guard let number = entry.media?.number, let season = entry.media?.snumber else { return nil }
    return EpisodeLabel.full(season: season, episode: number)
  }
}

/// A frame that lifts in focus, under it the title, the episode and when it was watched.
private struct HistoryCard: View {
  let title: String
  let episode: String?
  let date: Date?
  let frame: URL?
  @Environment(\.chromeMetrics) private var metrics

  var body: some View {
    let shape = RoundedRectangle(cornerRadius: metrics.posterCornerRadius, style: .continuous)
    VStack(alignment: .leading, spacing: metrics.posterStackSpacing) {
      Color.KinoPub.skeleton
        .aspectRatio(16.0 / 9.0, contentMode: .fit)
        .overlay {
          CachedImage(url: frame) { phase in
            if case .success(let image) = phase { image.resizable().scaledToFill() }
          }
        }
        .clipShape(shape)
        .contentShape(shape)
        .artworkLift(cornerRadius: metrics.posterCornerRadius)
      VStack(alignment: .leading, spacing: 4) {
        Text(verbatim: title)
          .font(.system(size: metrics.cardTitleSize, weight: .semibold))
          .foregroundStyle(Color.KinoPub.text)
        if let episode { line(Text(verbatim: episode)) }
        if let date { line(Text(date, format: .dateTime.day().month().hour().minute())) }
      }
      .lineLimit(1)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .showsArtInFocus(frame)
    .accessibilityElement(children: .combine)
  }

  private func line(_ text: Text) -> some View {
    text
      .font(.system(size: metrics.cardTextSize, weight: .medium))
      .foregroundStyle(Color.KinoPub.subtitle)
  }
}
