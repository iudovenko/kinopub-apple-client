//
//  DownloadsView.swift
//  KinoPubAppleClient
//
//  Created by Kirill Kunst on 22.07.2023.
//

#if !os(tvOS)
// No downloads on a TV (docs/specs/tvos.md §1.9).
import SwiftUI
import KinoPubBackend
import KinoPubKit
import KinoPubUI

struct DownloadsView: View {

  @Environment(NavigationState.self) var navigationState: NavigationState
  @Environment(ErrorHandler.self) var errorHandler: ErrorHandler
  @Environment(\.appContext) var appContext
  @State private var catalogHolder: LazyModel<DownloadsCatalog>
  private var catalog: DownloadsCatalog { catalogHolder.value }
  /// Downloads waiting for the delete confirmation.
  @State private var pendingDelete: PendingDelete?
  @State private var isEditing = false
  /// Selected rows in edit mode: `localFilename` of finished downloads, "show:<id>" of a show, ids of active ones.
  @State private var selection = Set<String>()
  /// Shows whose episodes are expanded.
  @State private var expandedShows = Set<Int>()
  @Environment(\.horizontalSizeClass) private var sizeClass
  /// A Mac: the downloads as cards in two columns. An iPhone and an iPad have the system's grouped list.
  private var showsCards: Bool { sizeClass == .regular && !metrics.showsArtHeaders && !isEditing }
  @Environment(\.chromeMetrics) private var metrics

  /// What a delete confirmation will remove (ids as in `selection`).
  private struct PendingDelete: Identifiable {
    let id = UUID()
    let title: String
    let message: String?
    let ids: Set<String>
  }

  /// Inside «Библиотека», which owns the navigation stack, the title and the switch.
  private let embedded: Bool

  /// Tells the library that rows are being picked.
  @Binding private var isPicking: Bool

  init(catalog: @autoclosure @escaping () -> DownloadsCatalog, embedded: Bool = false, isPicking: Binding<Bool> = .constant(false)) {
    _isPicking = isPicking
    _catalogHolder = State(wrappedValue: LazyModel(catalog))
    self.embedded = embedded
  }


  var body: some View {
    @Bindable var navigationState = navigationState
    if embedded {
      content
    } else {
      NavigationStack(path: $navigationState.downloadsRoutes) {
        content
          .navigationTitle("Downloads")
          // The big title on the row of the toolbar buttons, as in the mockup (no empty bar above the content).
          .inlineLargeTitle()
          .appRouteDestinations(appContext: appContext, errorHandler: errorHandler)
      }
    }
  }

  private var content: some View {
      ZStack {
        if catalog.isEmpty {
          emptyView
        } else if showsCards {
          downloadsGrid
        } else {
          downloadsList
        }
      }
      .background { PageBackground() }
      .toolbar { toolbarContent }
      .onChange(of: isEditing) { _, editing in isPicking = editing }
      .onDisappear { isPicking = false }
      .sensoryFeedback(.success, trigger: catalog.completedCount)
      .confirmationDialog(pendingDelete?.title ?? "",
                          isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }),
                          titleVisibility: .visible,
                          presenting: pendingDelete) { pending in
        Button("Downloads_Delete", role: .destructive) {
          catalog.delete(selection: pending.ids)
          selection.subtract(pending.ids)
          if catalog.isEmpty { isEditing = false }
        }
      } message: { pending in
        if let message = pending.message { Text(message) }
      }
      .onChange(of: catalog.isEmpty) { _, isEmpty in
        if isEmpty { isEditing = false; selection = [] }
      }
  }

  // MARK: - Toolbar

  @ToolbarContentBuilder
  private var toolbarContent: some ToolbarContent {
    // Beside the library's switch there is no room for «Выбрать»: it is in the menu.
    if !catalog.isEmpty, isEditing || !metrics.showsArtHeaders {
      ToolbarItem(placement: .primaryTrailing) {
        Button(action: toggleEditing) {
          Text(isEditing ? "Downloads_DoneEditing" : "Downloads_Select")
        }
      }
    }
    if isEditing {
      ToolbarItem(placement: .secondaryLeading) {
        Button(role: .destructive) {
          confirmDeleteSelection()
        } label: {
          Text("Downloads_DeleteSelected \(selection.count)")
        }
        .destructiveTint()
        .disabled(selection.isEmpty)
      }
    } else {
      ToolbarItem(placement: .primaryTrailing) {
        optionsMenu
      }
    }
  }

  private func toggleEditing() {
    withAnimation {
      isEditing.toggle()
      if !isEditing { selection = [] }
    }
  }

  private var optionsMenu: some View {
    Menu {
      if metrics.showsArtHeaders, !catalog.isEmpty {
        Button(action: toggleEditing) { Label("Downloads_Select", systemImage: "checkmark.circle") }
      }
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
      Label("Downloads_Options", systemImage: "ellipsis")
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
    .modifier(DownloadsListStyle())
    .listEditing(isEditing)
  }

  @ViewBuilder
  private var storageSection: some View {
    let summary = catalog.storageSummary
    if summary.appBytes > 0 || summary.availableBytes != nil {
      Section {
        DownloadsStorageHeader(summary: summary)
          .selectionDisabled()
          .listRowBackground(Color.clear)
          .listRowSeparator(.hidden)
          .listRowInsets(metrics.showsArtHeaders ? EdgeInsets(top: 0, leading: 4, bottom: 0, trailing: 4)
                         : EdgeInsets(top: 0, leading: 20, bottom: 4, trailing: 20))
      }
    }
  }

  private var activeCount: Int {
    #if DEBUG
    catalog.activeDownloads.count + DesignFixtures.activeDownloads(isActiveEmpty: catalog.activeDownloads.isEmpty).count
    #else
    catalog.activeDownloads.count
    #endif
  }

  var activeDownloadsList: some View {
    Section {
      #if DEBUG
      // Design fixtures: one row in each state of the designer's board (their buttons do nothing).
      ForEach(DesignFixtures.activeDownloads(isActiveEmpty: catalog.activeDownloads.isEmpty)) { info in
        ActiveDownloadRow(download: info, isWaitingForWiFi: info.id == "fixture.wifi",
                          onToggle: {}, onCancel: {}, onDownloadNow: {})
          .selectionDisabled()
          .modifier(DownloadCardRow())
          .modifier(CancelSwipe {})
      }
      #endif
      ForEach(catalog.activeDownloads) { download in
        // No NavigationLink: an unfinished download cannot be played, and a link swallowed taps on the row buttons.
        ActiveDownloadRow(download: ActiveDownloadInfo(download),
                          isWaitingForWiFi: catalog.isWaitingForWiFi(download),
                          onToggle: { catalog.toggle(download: download) },
                          onCancel: { catalog.cancel(download: download) },
                          onDownloadNow: { catalog.downloadNow(download) })
          .tag(download.id)
          .modifier(DownloadCardRow())
          .modifier(CancelSwipe { catalog.cancel(download: download) })
      }
      .onDelete(perform: { indexSet in
        catalog.deleteActiveDownload(at: indexSet)
      })
    } header: {
      activeHeader
    }
  }

  @ViewBuilder
  private var activeHeader: some View {
    if activeCount > 0 {
      HStack(alignment: .firstTextBaseline) {
        sectionTitle("Downloads_ActiveCount \(activeCount)")
        Spacer()
        if catalog.isWiFiOnly {
          Text("Downloads_WiFiOnly")
            .font(.footnote)
            .foregroundStyle(Color.KinoPub.subtitle)
        }
      }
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
      if !catalog.downloadedItems.isEmpty { sectionTitle("Downloads_Done") }
    }
  }

  private func sectionTitle(_ key: LocalizedStringKey) -> some View {
    Text(key)
      .font(.title3.weight(.bold))
      .foregroundStyle(Color.KinoPub.text)
      .textCase(nil)
      .accessibilityAddTraits(.isHeader)
  }

  private func singleRow(_ fileInfo: DownloadedFileInfo<DownloadMeta>) -> some View {
    PlayerLink(item: fileInfo.metadata) {
      DownloadedItemView(mediaItem: fileInfo.metadata, sizeOnDisk: fileInfo.sizeOnDisk)
    }
    .accessibilityIdentifier("downloads.single")
    .tag(fileInfo.localFilename)
    .modifier(DownloadCardRow())
    .swipeActions(edge: .trailing) {
      deleteButton { confirmDelete(fileInfo) }
    }
    .titleActions(menu(fileInfo))
  }

  private func showGroup(_ group: DownloadShowGroup<DownloadMeta>) -> some View {
    DisclosureGroup(isExpanded: Binding(get: { expandedShows.contains(group.groupID) },
                                        set: { if $0 { expandedShows.insert(group.groupID) } else { expandedShows.remove(group.groupID) } })) {
      ForEach(group.episodes, id: \.localFilename) { fileInfo in
        PlayerLink(item: fileInfo.metadata) {
          DownloadedEpisodeRow(item: fileInfo, includeSeason: group.spansSeveralSeasons)
        }
        .accessibilityIdentifier("downloads.episode")
        .tag(fileInfo.localFilename)
        .swipeActions(edge: .trailing) {
          deleteButton { confirmDelete(fileInfo) }
        }
        .titleActions(menu(fileInfo))
      }
    } label: {
      DownloadedShowRow(group: group)
        .accessibilityIdentifier("downloads.show")
        .titleActions(menu(group))
    }
    .tag(group.id)
    .swipeActions(edge: .trailing) {
      deleteButton { confirmDelete(group) }
    }
    .modifier(DownloadCardRow())
  }

  // MARK: - Two columns (iPad)

  /// iPad: the grid lives outside the List. A List cell has one context menu, so two cards in one row shared a
  /// single long-press menu (the right card opened its neighbour's). «Выбрать» goes back to the List.
  private var downloadsGrid: some View {
    ScrollView {
      cards
        .padding(.horizontal, 20)
        .padding(.bottom, 20)
    }
    .background(Color.KinoPub.background)
  }

  private var cards: some View {
      LazyVStack(alignment: .leading, spacing: 10) {
        let summary = catalog.storageSummary
        if summary.appBytes > 0 || summary.availableBytes != nil {
          DownloadsStorageHeader(summary: summary)
            .padding(.bottom, 4)
        }
        activeHeader
        #if DEBUG
        ForEach(DesignFixtures.activeDownloads(isActiveEmpty: catalog.activeDownloads.isEmpty)) { info in
          ActiveDownloadRow(download: info, isWaitingForWiFi: info.id == "fixture.wifi",
                            onToggle: {}, onCancel: {}, onDownloadNow: {})
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .modifier(DownloadCard())
        }
        #endif
        ForEach(catalog.activeDownloads) { download in
          ActiveDownloadRow(download: ActiveDownloadInfo(download),
                            isWaitingForWiFi: catalog.isWaitingForWiFi(download),
                            onToggle: { catalog.toggle(download: download) },
                            onCancel: { catalog.cancel(download: download) },
                            onDownloadNow: { catalog.downloadNow(download) })
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .modifier(DownloadCard())
        }
        if !catalog.downloadedItems.isEmpty {
          sectionTitle("Downloads_Done")
            .padding(.top, 8)
        }
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 14, alignment: .top), count: sizeClass == .regular ? 2 : 1),
                  alignment: .leading, spacing: 14) {
          ForEach(catalog.libraryEntries) { entry in
            libraryCard(entry)
          }
        }
      }
  }

  /// One card of the two-column grid: a film plays on tap, a show opens its episodes inside the card.
  /// Deleting is in the long-press menu and in «Выбрать» (a swipe would act on the whole row of two).
  @ViewBuilder
  private func libraryCard(_ entry: DownloadLibraryEntry<DownloadMeta>) -> some View {
    switch entry {
    case .single(let fileInfo):
      PlayerLink(item: fileInfo.metadata) {
        DownloadedItemView(mediaItem: fileInfo.metadata, sizeOnDisk: fileInfo.sizeOnDisk)
          .padding(.horizontal, 10)
          .padding(.vertical, 8)
          .modifier(DownloadCard())
      }
      .buttonStyle(.plain)
      .accessibilityIdentifier("downloads.single")
      .titleActions(menu(fileInfo))
      .frame(maxWidth: .infinity)
    case .show(let group):
      let expanded = expandedShows.contains(group.groupID)
      VStack(alignment: .leading, spacing: 0) {
        Button {
          withAnimation {
            if expanded { expandedShows.remove(group.groupID) } else { expandedShows.insert(group.groupID) }
          }
        } label: {
          HStack {
            DownloadedShowRow(group: group)
            Image(systemName: "chevron.right")
              .font(.footnote.weight(.semibold))
              .foregroundStyle(Color.KinoPub.subtitle)
              .rotationEffect(.degrees(expanded ? 90 : 0))
          }
          .padding(.horizontal, 10)
          .padding(.vertical, 8)
          .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("downloads.show")
        .titleActions(menu(group))
        if expanded {
          ForEach(group.episodes, id: \.localFilename) { fileInfo in
            Divider().overlay { Color.white.opacity(0.06) }
            PlayerLink(item: fileInfo.metadata) {
              DownloadedEpisodeRow(item: fileInfo, includeSeason: group.spansSeveralSeasons)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("downloads.episode")
            .titleActions(menu(fileInfo))
          }
        }
      }
      .modifier(DownloadCard())
      .frame(maxWidth: .infinity)
    }
  }

  /// The shared title actions (the page of the film or show) plus «Удалить».
  private func menu(_ fileInfo: DownloadedFileInfo<DownloadMeta>) -> TitleMenu {
    let meta = fileInfo.metadata
    return TitleMenu(subject: TitleSubject(id: meta.groupID, isSeries: meta.episodeNumber != nil, title: meta.groupTitle),
                     idPrefix: "downloads",
                     extras: [.custom("delete", "Downloads_Delete", "trash", role: .destructive) { confirmDelete(fileInfo) }])
  }

  private func menu(_ group: DownloadShowGroup<DownloadMeta>) -> TitleMenu {
    TitleMenu(subject: TitleSubject(id: group.groupID, isSeries: true, title: group.title),
              idPrefix: "downloads",
              extras: [.custom("deleteAll", "Downloads_DeleteAllEpisodes", "trash", role: .destructive) { confirmDelete(group) }])
  }

  private func deleteButton(_ action: @escaping () -> Void) -> some View {
    Button(role: .destructive, action: action) {
      Label("Downloads_Delete", systemImage: "trash")
    }
    .destructiveTint()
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
    MessageStateView(systemImage: "arrow.down.to.line", title: "You don't have any downloads yet",
                     message: "Downloads_EmptyHint",
                     primary: .init("Downloads_FindSomething", systemImage: "safari",
                                    identifier: "downloads.empty.find") { navigationState.selectedTab = .search },
                     identifier: "downloads.empty")
    .frame(maxWidth: .infinity, maxHeight: .infinity)
  }
}

/// The card look of a two-column cell.
private struct DownloadCard: ViewModifier {
  func body(content: Content) -> some View {
    content
      .background(
        RoundedRectangle(cornerRadius: 16, style: .continuous)
          .fill(Color.white.opacity(0.06))
          .overlay { RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.white.opacity(0.06)) }
      )
      .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
  }
}

/// A row of the Downloads list as a card (as in the mockup), the list itself plain on black.
private struct DownloadCardRow: ViewModifier {
  @Environment(\.chromeMetrics) private var metrics

  func body(content: Content) -> some View {
    if metrics.showsArtHeaders { content } else { card(content) }
  }

  private func card(_ content: Content) -> some View {
    content
      .padding(.vertical, 8)
      .listRowSeparator(.hidden)
      .listRowInsets(EdgeInsets(top: 0, leading: 30, bottom: 0, trailing: 30))
      .listRowBackground(
        RoundedRectangle(cornerRadius: 16, style: .continuous)
          .fill(Color.white.opacity(0.06))
          .overlay { RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.white.opacity(0.06)) }
          .padding(.horizontal, 20)
      )
  }
}

/// «Отменить» on a swipe, where the row has no ✕ of its own (an iPhone and an iPad).
private struct CancelSwipe: ViewModifier {
  let action: () -> Void
  @Environment(\.chromeMetrics) private var metrics

  init(_ action: @escaping () -> Void) { self.action = action }

  func body(content: Content) -> some View {
    if metrics.showsArtHeaders {
      content
        // The line starts under the words, past the cover.
        .alignmentGuide(.listRowSeparatorLeading) { _ in 74 }
        .swipeActions(edge: .trailing) {
          Button(role: .destructive, action: action) { Label("Download_Cancel", systemImage: "xmark") }
        }
    } else {
      content
    }
  }
}

/// The system's grouped list on an iPhone and an iPad; the cards on black elsewhere.
private struct DownloadsListStyle: ViewModifier {
  @Environment(\.chromeMetrics) private var metrics

  func body(content: Content) -> some View {
    if metrics.showsArtHeaders {
      content
    } else {
      content.listStyle(.plain).rowSpacing(10).hidesScrollBackground()
    }
  }
}

#Preview {

  let database = DownloadedFilesDatabase<DownloadMeta>(fileSaver: FileSaver())

  let downloadManager = DownloadManager<DownloadMeta>(fileSaver: FileSaver(), database: database)

  DownloadsView(catalog: DownloadsCatalog(downloadsDatabase: database,
                                          downloadManager: downloadManager))
}
#endif
