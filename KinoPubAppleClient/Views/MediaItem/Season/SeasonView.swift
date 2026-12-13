//
//  SeasonView.swift
//  KinoPubAppleClient
//
//  Created by Kirill Kunst on 4.11.2023.
//

import Foundation
import SwiftUI
import KinoPubUI
import KinoPubBackend

struct SeasonView: View {
  @StateObject private var model: SeasonModel
  @Environment(\.appContext) private var appContext
  @EnvironmentObject private var errorHandler: ErrorHandler
  /// Local watched state per episode number; seeded from the loaded season and refreshed after each toggle.
  @State private var watchedEpisodes: Set<Int> = []
  @State private var seeded = false
  
  init(model: @autoclosure @escaping () -> SeasonModel) {
    _model = StateObject(wrappedValue: model())
  }
  
  @Environment(\.horizontalSizeClass) private var sizeClass

  var cellSize: Double { sizeClass == .compact ? 150 : 220 }
  
  var body: some View {
    VStack {
      listView
    }
    .navigationTitle(model.season.fixedTitle)
    .background(Color.KinoPub.background)
    .toolbar {
      ToolbarItem(placement: .primaryAction) {
        Button {
          toggle(episode: nil)
        } label: {
          Label(allWatched ? "Mark_Season_Unwatched" : "Mark_Season_Watched",
                systemImage: allWatched ? "eye.slash" : "eye")
        }
        .disabled(model.season.mediaId == nil)
      }
    }
    .sensoryFeedback(.selection, trigger: watchedEpisodes)
    .onAppear {
      guard !seeded else { return }
      seeded = true
      watchedEpisodes = Set(model.season.episodes.filter { $0.watching.status == 1 }.map(\.number))
    }
  }

  private var allWatched: Bool {
    !model.season.episodes.isEmpty && model.season.episodes.allSatisfy { watchedEpisodes.contains($0.number) }
  }

  /// Toggles one episode (or the whole season when `episode` is nil). The UI updates right away;
  /// the server state is re-synced afterwards and the change is rolled back if the request fails.
  private func toggle(episode: Episode?) {
    guard let mediaId = model.season.mediaId else { return }
    let seasonNumber = model.season.number
    let previous = watchedEpisodes
    if let episode {
      if watchedEpisodes.contains(episode.number) {
        watchedEpisodes.remove(episode.number)
      } else {
        watchedEpisodes.insert(episode.number)
      }
    } else if allWatched {
      watchedEpisodes.removeAll()
    } else {
      watchedEpisodes = Set(model.season.episodes.map(\.number))
    }
    Task { @MainActor in
      do {
        try await appContext.actionsService.toggleWatching(id: mediaId, video: episode?.number, season: seasonNumber)
      } catch {
        watchedEpisodes = previous
        errorHandler.setError(error)
        return
      }
      if let watch = try? await appContext.actionsService.fetchWatchMark(id: mediaId, video: nil, season: nil),
         let season = watch.item.seasons?.first(where: { $0.number == seasonNumber }) {
        watchedEpisodes = Set(season.episodes.filter { $0.status == 1 }.map(\.number))
      }
    }
  }
  
  var gridLayout: [GridItem] {
    [GridItem(.adaptive(minimum: cellSize), spacing: 16, alignment: .top)]
  }
  
  var listView: some View {
    ScrollView {
      LazyVGrid(columns: gridLayout, content: {
        ForEach(model.season.episodes, id: \.id) { item in
          NavigationLink(value: model.linkProvider.player(for: model.filledEpisode(item))) {
            SeasonItemView(episode: item)
              .overlay(alignment: .topTrailing) {
                if watchedEpisodes.contains(item.number) {
                  Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.white, Color.KinoPub.accent)
                    .accessibilityLabel("A11y_Watched")
                    .padding(6)
                }
              }
              .padding(.bottom, 16)
          }
          .contextMenu {
            Button {
              toggle(episode: item)
            } label: {
              Label(watchedEpisodes.contains(item.number) ? "Mark_Unwatched" : "Mark_Watched",
                    systemImage: watchedEpisodes.contains(item.number) ? "eye.slash" : "eye")
            }
          }
#if os(macOS)
          .buttonStyle(PlainButtonStyle())
#endif
        }
      })
      .padding(.horizontal, 16)
    }
  }
}
