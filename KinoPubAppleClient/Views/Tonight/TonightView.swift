//
//  TonightView.swift
//  KinoPubAppleClient
//

import SwiftUI
import KinoPubUI
import KinoPubBackend
import KinoPubLogging
import OSLog

/// Picks a random title from a bookmark folder (by default the "watch later" one), without repeats until the
/// folder is used up.
@MainActor
final class TonightModel: ObservableObject {

  enum Phase { case loading, ready, empty, failed }

  @Published private(set) var phase: Phase = .loading
  @Published private(set) var folders: [Bookmark] = []
  @Published private(set) var folder: Bookmark?
  @Published private(set) var current: MediaItem?

  private var picker = TonightPicker(items: [])
  private let content: VideoContentService

  init(content: VideoContentService) {
    self.content = content
  }

  /// `preferredFolderId` is the remembered choice; falls back to the watch-later folder, then the first one.
  func load(preferredFolderId: Int) async {
    phase = .loading
    do {
      if folders.isEmpty { folders = try await content.fetchBookmarks().items }
      let chosen = folders.first { $0.id == preferredFolderId } ?? WatchLaterFolder.defaultFolder(in: folders)
      await select(chosen)
    } catch {
      Logger.app.error("Tonight folders failed: \(String(reflecting: error), privacy: .public)")
      phase = .failed
    }
  }

  func select(_ folder: Bookmark?) async {
    self.folder = folder
    current = nil
    guard let folder else { phase = .empty; return }
    phase = .loading
    do {
      let items = try await content.fetchBookmarkItems(id: "\(folder.id)").items
      picker = TonightPicker(items: items)
      current = picker.next()
      phase = current == nil ? .empty : .ready
    } catch {
      Logger.app.error("Tonight items failed: \(String(reflecting: error), privacy: .public)")
      phase = .failed
    }
  }

  func another() {
    if let next = picker.next() { current = next }
  }

  var canPickAnother: Bool { picker.count > 1 }
}

struct TonightView: View {

  @Environment(\.appContext) private var appContext
  @Environment(\.dismiss) private var dismiss
  @EnvironmentObject private var navigationState: NavigationState
  @StateObject private var model: TonightModel
  @AppStorage("tonightFolderId") private var folderId = 0
  @State private var isStarting = false

  init(content: VideoContentService) {
    _model = StateObject(wrappedValue: TonightModel(content: content))
  }

  var body: some View {
    NavigationStack {
      Group {
        switch model.phase {
        case .loading:
          ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
        case .failed:
          ErrorStateView(message: "Error_Server") { Task { await model.load(preferredFolderId: folderId) } }
        case .empty:
          ContentUnavailableView("Tonight_Empty", systemImage: "tray")
            .overlay(alignment: .bottom) { folderMenu.padding(.bottom, 40) }
        case .ready:
          if let item = model.current { content(for: item) }
        }
      }
      .navigationTitle("Tonight_Title")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .topBarLeading) { folderMenu }
        ToolbarItem(placement: .topBarTrailing) { Button("Filter_Done") { dismiss() } }
      }
    }
    .task { await model.load(preferredFolderId: folderId) }
  }

  private var folderMenu: some View {
    Menu {
      ForEach(model.folders, id: \.id) { folder in
        Button {
          folderId = folder.id
          Task { await model.select(folder) }
        } label: {
          if folder.id == model.folder?.id { Label(folder.title, systemImage: "checkmark") } else { Text(folder.title) }
        }
      }
    } label: {
      Label(model.folder?.title ?? String(localized: "Tonight_Folder"), systemImage: "folder")
    }
    .accessibilityIdentifier("tonight.folder")
  }

  private func content(for item: MediaItem) -> some View {
    ScrollView {
      VStack(spacing: 16) {
        CachedImage(url: URL(string: item.posters.big)) { phase in
          if case .success(let image) = phase {
            image.resizable().scaledToFit()
          } else {
            Color(uiColor: .secondarySystemFill).aspectRatio(2.0 / 3.0, contentMode: .fit)
          }
        }
        .frame(maxHeight: 420)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityIdentifier("tonight.poster")

        Text(item.localizedTitle)
          .font(.title2.weight(.bold))
          .multilineTextAlignment(.center)
          .accessibilityIdentifier("tonight.title")
        Text(subtitle(item))
          .font(.subheadline)
          .foregroundStyle(Color.KinoPub.subtitle)
          .multilineTextAlignment(.center)

        HStack(spacing: 12) {
          Button { open(item) } label: {
            Label("Tonight_Details", systemImage: "info.circle").frame(maxWidth: .infinity)
          }
          .buttonStyle(.bordered)
          Button { Task { await watch(item) } } label: {
            Label("Tonight_Watch", systemImage: "play.fill").frame(maxWidth: .infinity)
          }
          .buttonStyle(.borderedProminent)
          .disabled(isStarting)
        }
        .controlSize(.large)

        Button { model.another() } label: {
          Label("Tonight_Another", systemImage: "dice").frame(maxWidth: .infinity)
        }
        .buttonStyle(.bordered)
        .controlSize(.large)
        .disabled(!model.canPickAnother)
        .accessibilityIdentifier("tonight.another")
      }
      .padding(20)
      .frame(maxWidth: 520)
      .frame(maxWidth: .infinity)
    }
  }

  private func subtitle(_ item: MediaItem) -> String {
    var parts: [String] = []
    if item.year > 0 { parts.append("\(item.year)") }
    parts += item.genres.compactMap(\.title).prefix(3)
    if let rating = item.kinopoiskRating ?? item.imdbRating, rating > 0 { parts.append(String(format: "★ %.1f", rating)) }
    return parts.joined(separator: " · ")
  }

  private func open(_ item: MediaItem) {
    dismiss()
    navigationState.selectedTab = .main
    navigationState.mainRoutes.append(.details(item))
  }

  /// A movie starts right away (the folder list has no video files, so the details are loaded first); a series
  /// opens its page, which offers the right episode.
  private func watch(_ item: MediaItem) async {
    guard MediaType(rawValue: item.type)?.kind == .movies else { return open(item) }
    isStarting = true
    defer { isStarting = false }
    do {
      let loaded = try await appContext.contentService.fetchDetails(for: "\(item.id)").item
      dismiss()
      navigationState.player = PlayerPresentation(item: loaded, watchMode: .media)
    } catch {
      open(item)
    }
  }
}
