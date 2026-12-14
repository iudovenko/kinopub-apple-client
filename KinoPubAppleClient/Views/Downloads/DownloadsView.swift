//
//  DownloadsView.swift
//  KinoPubAppleClient
//
//  Created by Kirill Kunst on 22.07.2023.
//

import SwiftUI
import KinoPubBackend
import KinoPubKit

struct DownloadsView: View {

  @EnvironmentObject var navigationState: NavigationState
  @EnvironmentObject var errorHandler: ErrorHandler
  @Environment(\.appContext) var appContext
  @StateObject private var catalog: DownloadsCatalog
  /// Downloads waiting for the delete confirmation.
  @State private var pendingDelete: PendingDelete?
  @State private var editMode: EditMode = .inactive
  /// Selected rows in edit mode: `localFilename` of finished downloads, "show:<id>" of a show, ids of active ones.
  @State private var selection = Set<String>()
  /// Shows whose episodes are expanded.
  @State private var expandedShows = Set<Int>()

  /// What a delete confirmation will remove (ids as in `selection`).
  private struct PendingDelete: Identifiable {
    let id = UUID()
    let title: String
    let message: String?
    let ids: Set<String>
  }

  init(catalog: @autoclosure @escaping () -> DownloadsCatalog) {
    _catalog = StateObject(wrappedValue: catalog())
  }

  private var isEditing: Bool { editMode.isEditing }

  var body: some View {
    NavigationStack(path: $navigationState.downloadsRoutes) {
      ZStack {
        if catalog.isEmpty {
          emptyView
        } else {
          downloadsList
        }
      }
      .navigationTitle("Downloads")
      .background(Color.KinoPub.background)
      .toolbar { toolbarContent }
      .navigationDestination(for: DownloadsRoutes.self) { route in
        switch route {
        case .player(let item):
          PlayerView(manager: PlayerManager(playItem: item,
                                            watchMode: .media,
                                            downloadedFilesDatabase: appContext.downloadedFilesDatabase,
                                            actionsService: appContext.actionsService))
        case .trailerPlayer(let item):
          PlayerView(manager: PlayerManager(playItem: item,
                                            watchMode: .trailer,
                                            downloadedFilesDatabase: appContext.downloadedFilesDatabase,
                                            actionsService: appContext.actionsService))
        }
      }
      .sensoryFeedback(.success, trigger: catalog.completedCount)
      .confirmationDialog(pendingDelete?.title ?? "",
                          isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }),
                          titleVisibility: .visible,
                          presenting: pendingDelete) { pending in
        Button("Downloads_Delete", role: .destructive) {
          catalog.delete(selection: pending.ids)
          selection.subtract(pending.ids)
          if catalog.isEmpty { editMode = .inactive }
        }
      } message: { pending in
        if let message = pending.message { Text(message) }
      }
      .onChange(of: catalog.isEmpty) { _, isEmpty in
        if isEmpty { editMode = .inactive; selection = [] }
      }
    }
  }

  // MARK: - Toolbar

  @ToolbarContentBuilder
  private var toolbarContent: some ToolbarContent {
    if !catalog.isEmpty {
      ToolbarItem(placement: .topBarTrailing) {
        Button {
          withAnimation {
            editMode = isEditing ? .inactive : .active
            if !isEditing { selection = [] }
          }
        } label: {
          Text(isEditing ? "Downloads_DoneEditing" : "Downloads_Edit")
        }
      }
    }
    if isEditing {
      ToolbarItem(placement: .topBarLeading) {
        Button(role: .destructive) {
          confirmDeleteSelection()
        } label: {
          Text("Downloads_DeleteSelected \(selection.count)")
        }
        .disabled(selection.isEmpty)
      }
    } else {
      ToolbarItem(placement: .topBarTrailing) {
        optionsMenu
      }
    }
  }

  private var optionsMenu: some View {
    Menu {
      if catalog.canPauseAll {
        Button { catalog.pauseAll() } label: { Label("Downloads_PauseAll", systemImage: "pause.circle") }
      }
      if catalog.canResumeAll {
        Button { catalog.resumeAll() } label: { Label("Downloads_ResumeAll", systemImage: "play.circle") }
      }
      Toggle(isOn: Binding(get: { catalog.isWiFiOnly }, set: { catalog.setWiFiOnly($0) })) {
        Label("Downloads_WiFiOnly", systemImage: "wifi")
      }
    } label: {
      Label("Downloads_Options", systemImage: "ellipsis.circle")
    }
  }

  private func confirmDeleteSelection() {
    let ids = selection
    let count = DownloadLibrary.items(for: ids, in: catalog.libraryEntries).count
      + catalog.activeDownloads.filter { ids.contains($0.id) }.count
    guard count > 0 else { return }
    pendingDelete = PendingDelete(title: String(localized: "Downloads_DeleteSelectedTitle \(count)"),
                                  message: nil, ids: ids)
  }

  // MARK: - List

  var downloadsList: some View {
    List(selection: isEditing ? $selection : nil) {
      storageSection
      activeDownloadsList
      downloadedFilesList
    }
    .listStyle(.inset)
    .scrollContentBackground(.hidden)
    .background(Color.KinoPub.background)
    .environment(\.editMode, $editMode)
  }

  @ViewBuilder
  private var storageSection: some View {
    let summary = catalog.storageSummary
    if summary.appBytes > 0 || summary.availableBytes != nil {
      Section {
        DownloadsStorageHeader(summary: summary)
          .selectionDisabled()
      }
    }
  }

  var activeDownloadsList: some View {
    Section {
      ForEach(catalog.activeDownloads) { download in
        // No NavigationLink: an unfinished download cannot be played, and a link swallowed taps on the row buttons.
        ActiveDownloadRow(download: download,
                          isWaitingForWiFi: catalog.isWaitingForWiFi,
                          onToggle: { catalog.toggle(download: download) },
                          onCancel: { catalog.cancel(download: download) })
          .tag(download.id)
      }
      .onDelete(perform: { indexSet in
        catalog.deleteActiveDownload(at: indexSet)
      })
    } header: {
      if !catalog.activeDownloads.isEmpty { Text("Downloads_Active") }
    }
  }

  var downloadedFilesList: some View {
    Section {
      ForEach(catalog.libraryEntries) { entry in
        switch entry {
        case .single(let fileInfo):
          singleRow(fileInfo)
        case .show(let group):
          showGroup(group)
        }
      }
    } header: {
      if !catalog.downloadedItems.isEmpty { Text("Downloads_Done") }
    }
  }

  private func singleRow(_ fileInfo: DownloadedFileInfo<DownloadMeta>) -> some View {
    NavigationLink(value: DownloadsRoutes.player(fileInfo.metadata)) {
      DownloadedItemView(mediaItem: fileInfo.metadata, sizeOnDisk: fileInfo.sizeOnDisk)
    }
    .accessibilityIdentifier("downloads.single")
    .tag(fileInfo.localFilename)
    .swipeActions(edge: .trailing) {
      deleteButton { confirmDelete(fileInfo) }
    }
    .contextMenu {
      deleteButton { confirmDelete(fileInfo) }
    }
  }

  private func showGroup(_ group: DownloadShowGroup<DownloadMeta>) -> some View {
    DisclosureGroup(isExpanded: Binding(get: { expandedShows.contains(group.groupID) },
                                        set: { if $0 { expandedShows.insert(group.groupID) } else { expandedShows.remove(group.groupID) } })) {
      ForEach(group.episodes, id: \.localFilename) { fileInfo in
        NavigationLink(value: DownloadsRoutes.player(fileInfo.metadata)) {
          DownloadedEpisodeRow(item: fileInfo, includeSeason: group.spansSeveralSeasons)
        }
        .accessibilityIdentifier("downloads.episode")
        .tag(fileInfo.localFilename)
        .swipeActions(edge: .trailing) {
          deleteButton { confirmDelete(fileInfo) }
        }
        .contextMenu {
          deleteButton { confirmDelete(fileInfo) }
        }
      }
    } label: {
      DownloadedShowRow(group: group)
        .accessibilityIdentifier("downloads.show")
        .contextMenu {
          Button(role: .destructive) { confirmDelete(group) } label: {
            Label("Downloads_DeleteAllEpisodes", systemImage: "trash")
          }
        }
    }
    .tag(group.id)
    .swipeActions(edge: .trailing) {
      deleteButton { confirmDelete(group) }
    }
  }

  private func deleteButton(_ action: @escaping () -> Void) -> some View {
    Button(role: .destructive, action: action) {
      Label("Downloads_Delete", systemImage: "trash")
    }
  }

  private func confirmDelete(_ fileInfo: DownloadedFileInfo<DownloadMeta>) {
    let meta = fileInfo.metadata
    let name = [meta.groupTitle, meta.episodeLabel()].compactMap { $0 }.joined(separator: " · ")
    pendingDelete = PendingDelete(title: String(localized: "Downloads_DeleteTitle"), message: name,
                                  ids: [fileInfo.localFilename])
  }

  private func confirmDelete(_ group: DownloadShowGroup<DownloadMeta>) {
    pendingDelete = PendingDelete(title: String(localized: "Downloads_DeleteShowTitle"),
                                  message: "\(group.title) · \(String(localized: "Downloads_EpisodesCount \(group.episodes.count)"))",
                                  ids: [group.id])
  }

  // MARK: - Empty state

  var emptyView: some View {
    ContentUnavailableView {
      Label("You don't have any downloads yet", systemImage: "arrow.down.circle")
    } description: {
      Text("Downloads_EmptyHint")
    } actions: {
      Button {
        navigationState.selectedTab = .search
      } label: {
        Label("Downloads_FindSomething", systemImage: "magnifyingglass")
      }
      .buttonStyle(.borderedProminent)
      .tint(Color.KinoPub.accent)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(Color.KinoPub.background)
  }
}

struct DownloadsView_Previews: PreviewProvider {
  static var previews: some View {

    let database = DownloadedFilesDatabase<DownloadMeta>(fileSaver: FileSaver())

    let downloadManager = DownloadManager<DownloadMeta>(fileSaver: FileSaver(), database: database)

    DownloadsView(catalog: DownloadsCatalog(downloadsDatabase: database,
                                            downloadManager: downloadManager))
  }
}
