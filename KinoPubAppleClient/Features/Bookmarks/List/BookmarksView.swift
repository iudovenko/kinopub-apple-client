//
//  BookmarksView.swift
//  KinoPubAppleClient
//
//  Created by Kirill Kunst on 22.07.2023.
//

import SwiftUI
import KinoPubUI
import KinoPubBackend

struct BookmarksView: View {
  @Environment(\.screenInset) private var screenInset
  @Environment(\.horizontalSizeClass) private var sizeClass
  @Environment(\.chromeMetrics) private var metrics
  @Environment(NavigationState.self) var navigationState: NavigationState
  @Environment(AuthState.self) var authState: AuthState
  @Environment(ErrorHandler.self) var errorHandler: ErrorHandler
  @Environment(NetworkMonitor.self) var network: NetworkMonitor
  @Environment(\.appContext) var appContext
  @State private var catalogHolder: LazyModel<BookmarksCatalog>
  private var catalog: BookmarksCatalog { catalogHolder.value }
  /// A TV: the folder chip that takes the focus when Home's library shelf opens a folder (the system leaves it on the
  /// tab bar after a tab switch made in code).
  @FocusState private var focusedFolder: Int?
  
  /// Inside «Библиотека», which owns the navigation stack, the title and the switch.
  private let embedded: Bool

  init(catalog: @autoclosure @escaping () -> BookmarksCatalog, embedded: Bool = false) {
    _catalogHolder = State(wrappedValue: LazyModel(catalog))
    self.embedded = embedded
  }
  
  var body: some View {
    @Bindable var navigationState = navigationState
    if embedded {
      content
    } else {
      NavigationStack(path: $navigationState.bookmarksRoutes) {
        content
          .navigationTitle("Bookmarks")
          // The big title on the row of the toolbar buttons, as in the mockup (no empty bar above the content).
          .inlineLargeTitle()
          // TV: the tab bar names the tab; the grey bar title is not shown (as on Обзор).
          .hidesNavigationBar(!metrics.tabRootShowsTitle)
          .appRouteDestinations(appContext: appContext, errorHandler: errorHandler)
      }
    }
  }

  private var content: some View {
    @Bindable var errorHandler = errorHandler
    return Group {
        if catalog.loadFailed {
          ErrorStateView(message: network.isOnline ? "Error_Server" : "Error_Offline") { Task { await catalog.refresh() } }
            .onReceive(NotificationCenter.default.publisher(for: .networkRestored)) { _ in Task { await catalog.refresh() } }
        } else if catalog.isLoaded && catalog.items.isEmpty {
          emptyView
        } else {
          bookmarksList
        }
      }
      .fullBleedContent()
      .background { Color.KinoPub.background.ignoresSafeArea() }
      .refreshable(action: catalog.refresh)
      .task {
        await catalog.fetchItems()
      }
      // A folder asked for from Home's library shelves.
      .onChange(of: navigationState.requestedBookmarkFolder, initial: true) { _, folder in
        guard let folder else { return }
        navigationState.didOpenBookmarkFolder()
        if catalog.isLoaded, folder != catalog.selectedFolderId { Task { await catalog.select(folderId: folder) } }
        guard metrics.wallTitleSize != nil else { return }
        // The tab bar may still be settling and refuse the first request (as on Home's banner): asks a few times.
        Task {
          for _ in 0..<8 {
            try? await Task.sleep(for: .milliseconds(250))
            if focusedFolder == folder { break }
            focusedFolder = folder
          }
        }
      }
      .handleError(state: $errorHandler.state)
  }
  
  var emptyView: some View {
    MessageStateView(systemImage: "bookmark", title: "No bookmarks yet", message: "Bookmarks_Empty_Hint",
                     primary: .init("Bookmarks_OpenDiscover", systemImage: "safari",
                                    identifier: "bookmarks.empty.discover") { navigationState.selectedTab = .search },
                     identifier: "bookmarks.empty")
  }

  /// One screen as in the mockup: the folders as a segmented control, then the picked folder's titles as a grid.
  var bookmarksList: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 14) {
        if metrics.wallTitleSize != nil {
          // A TV: the folders and the order in one row; the tab names the page, the chips count the titles.
          HStack(spacing: 24) {
            folderSegments
            if showsGrid { orderMenu }
          }
          .padding(.trailing, screenInset)
          // Up from any poster, even under the middle of a short row of chips, lands on the folders, not past them
          // on the tab bar; coming into the row (Down from the tab, Up from a poster) the picked folder takes the
          // focus, not whatever is nearest (the order menu at the far end, under the tab).
          .defaultFocus($focusedFolder, catalog.selectedFolderId, priority: .userInitiated)
          .focusGroup()
          // And when the system still lands elsewhere in the row (the nearest chip under the tab), on to the open
          // folder: the folders follow the focus, and landing on another one would open it.
          .onChange(of: focusedFolder) { old, new in
            if old == nil, let new, new != catalog.selectedFolderId, let open = catalog.selectedFolderId { focusedFolder = open }
          }
        } else {
          folderSegments
        }
        folderContent
      }
      .padding(.vertical, 8)
    }
    .standardPosterContextActions(contentService: appContext.contentService,
                                  onBookmarksChanged: { Task { await catalog.refreshAfterBookmarkChange() } })
  }

  private var folderSegments: some View {
    BookmarkFolderSegments(folders: catalog.items, selected: catalog.selectedFolderId, focused: $focusedFolder) { id in
      Task { await catalog.select(folderId: id) }
    }
    .skeleton(enabled: !catalog.isLoaded)
  }

  /// The folder's titles (not an error or the empty folder) are shown.
  private var showsGrid: Bool {
    !catalog.folderFailed && !(catalog.folderLoaded && catalog.folderItems.isEmpty)
  }

  @ViewBuilder
  private var folderContent: some View {
    if catalog.folderFailed {
      ErrorStateView(message: network.isOnline ? "Error_Server" : "Error_Offline") { Task { await catalog.fetchFolderItems() } }
        .frame(minHeight: 320)
    } else if catalog.folderLoaded && catalog.folderItems.isEmpty {
      MessageStateView(systemImage: "bookmark", title: "This folder is empty", message: "Bookmarks_EmptyFolder_Hint",
                       primary: .init("Bookmarks_OpenDiscover", systemImage: "safari",
                                      identifier: "bookmarks.emptyFolder.discover") {
                         navigationState.selectedTab = .search
                       },
                       identifier: "bookmarks.emptyFolder")
        .frame(minHeight: 360)
    } else {
      if metrics.wallTitleSize == nil {
        header
          .padding(.horizontal, screenInset)
      }
      LazyVGrid(columns: PosterGrid.columns(sizeClass, metrics: metrics), spacing: PosterGrid.rowSpacing(sizeClass, metrics: metrics)) {
        ForEach(catalog.sortedItems) { item in
          if item.skeleton ?? false {
            ContentItemView(mediaItem: item, showsStatus: true)
          } else {
            NavigationLink(value: AppRoute.details(item)) {
              ContentItemView(mediaItem: item, showsStatus: true)
            }
            .cardButtonStyle()
            .opensTitle(item.id)
            .accessibilityIdentifier("bookmarks.poster")
          }
        }
      }
      .padding(.horizontal, screenInset)
      // Room for a first-row poster's lift (a TV): it grew right into the folders' bar.
      .padding(.top, metrics.cardFocusRoom)
    }
  }

  /// «По порядку ▾  9 тайтлов»: the API has no date added, so only a local order.
  private var header: some View {
    HStack(alignment: .firstTextBaseline, spacing: 10) {
      orderMenu
      if catalog.folderLoaded {
        Text("Bookmark_ItemsCount \(catalog.folderItems.count)")
          .font(.subheadline)
          .foregroundStyle(Color.KinoPub.subtitle)
      }
      Spacer(minLength: 0)
    }
  }

  private var orderMenu: some View {
    @Bindable var catalog = catalog
    return Menu {
      Picker("Bookmarks_Order", selection: $catalog.order) {
        ForEach(BookmarksCatalog.Order.allCases) { order in
          Text(Self.title(of: order)).tag(order)
        }
      }
    } label: {
      HStack(spacing: 4) {
        Text(Self.title(of: catalog.order))
        Image(systemName: "chevron.down").font(.caption.weight(.bold))
      }
      .font(metrics.chipTextSize.map { .system(size: $0, weight: .semibold) } ?? .title3.weight(.bold))
      .foregroundStyle(Color.KinoPub.text)
      .fixedSize()
    }
    .accessibilityIdentifier("bookmarks.sort")
  }

  private static func title(of order: BookmarksCatalog.Order) -> LocalizedStringKey {
    switch order {
    case .server: return "Bookmarks_Order_Server"
    case .title: return "Bookmarks_Order_Title"
    case .year: return "Bookmarks_Order_Year"
    }
  }
}

/// Bookmark folders as a segmented control with their counts: the shown one is a white pill with black text.
private struct BookmarkFolderSegments: View {
  @Environment(\.screenInset) private var screenInset
  @Environment(\.chromeMetrics) private var metrics
  let folders: [Bookmark]
  let selected: Int?
  var focused: FocusState<Int?>.Binding
  let onSelect: (Int) -> Void

  var body: some View {
    ScrollViewReader { proxy in
      ScrollView(.horizontal) {
        HStack(spacing: 2) {
          ForEach(folders, id: \.id) { folder in
            let isSelected = folder.id == selected
            Button {
              onSelect(folder.id)
            } label: {
              HStack(spacing: 5) {
                // A TV takes the kind chips' sizes (the touch sizes are lost beside its big sort menu).
                Text(verbatim: BookmarkFolderTitle.localized(folder.title))
                  .font(metrics.chipTextSize.map { .system(size: $0, weight: .semibold) } ?? .subheadline.weight(.semibold))
                Text(verbatim: folder.count)
                  .font(metrics.chipTextSize.map { .system(size: $0) } ?? .subheadline)
                  // On a white picked chip a darker black; a TV's picked chip is not white (`chipSelection`).
                  .foregroundStyle(isSelected && !metrics.focusPaintsChipsWhite ? Color.black.opacity(0.55)
                                                                               : Color.KinoPub.subtitle)
              }
              .padding(.horizontal, metrics.chipPadding ?? 14)
              .frame(minHeight: metrics.chipHeight ?? 34)
              .chipSelection(isSelected)
              .contentShape(Capsule())
              // A TV: the folder the focus rests on opens, as the system's top tabs.
              .selectsOnFocus(isSelected: isSelected) { onSelect(folder.id) }
            }
            .chipButtonStyle()
            .focused(focused, equals: folder.id)
            .accessibilityAddTraits(isSelected ? .isSelected : [])
            .accessibilityIdentifier("bookmarks.folder")
            .id(folder.id)
          }
        }
        .padding(3)
        .background(Color(white: 118 / 255).opacity(0.24), in: Capsule())
        .padding(.horizontal, screenInset)
      }
      .scrollIndicators(.never)
      .shelfScrollClip()
      .sensoryFeedback(.selection, trigger: selected)
      .onAppear { if let selected { proxy.scrollTo(selected, anchor: .center) } }
    }
  }
}

#Preview {
  BookmarksView(catalog: BookmarksCatalog(itemsService: VideoContentServiceMock(),
                                          authState: AuthState(authService: AuthorizationServiceMock(), accessTokenService: AccessTokenServiceMock()),
                                          errorHandler: ErrorHandler()))
}
