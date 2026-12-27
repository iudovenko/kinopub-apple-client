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
  /// The focused title's art behind the page.
  @State private var backdrop = FocusedArt()
  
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
        } else if metrics.showsArtHeaders {
          artPage
        } else {
          bookmarksList
        }
      }
      .fullBleedContent()
      .background {
        if metrics.libraryTitleSize != nil {
          FocusedArtBackdrop(art: backdrop)
        } else {
          PageBackground()
        }
      }
      .onChange(of: catalog.folderItems.first?.id) { showFirstArt() }
      .pageRefreshable { await catalog.refresh() }
      .task {
        await catalog.fetchItems()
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
        if let size = metrics.libraryTitleSize {
          headline(size: size)
          if catalog.isLoaded, catalog.items.count > 1 { segments }
        } else {
          segments
            .skeleton(enabled: !catalog.isLoaded)
        }
        folderContent
      }
      .padding(.vertical, metrics.libraryTitleSize == nil ? 8 : metrics.screenVerticalInset)
    }
  }

  /// iPhone and iPad: the folder's name on a big frame of one of its titles, the folders and the order under it.
  private var artPage: some View {
    let isBare = catalog.folderFailed || (catalog.folderLoaded && catalog.folderItems.isEmpty)
    return ArtScroll(title: nil, art: catalog.folderLoaded ? PageArt.first(of: catalog.sortedItems) : nil, showsArt: !isBare) {
      VStack(alignment: .leading, spacing: 14) {
        if catalog.isLoaded, let folder = catalog.selectedFolder {
          PageHeadline(title: Text(verbatim: BookmarkFolderTitle.localized(folder.title)),
                       subtitle: Text("Bookmark_ItemsCount \(catalog.folderLoaded ? catalog.folderCount : Int(folder.count) ?? 0)"))
            .contentTransition(.opacity)
        } else {
          SkeletonBar(width: 240, height: metrics.pageTitleSize * 0.8)
          SkeletonBar(width: 110, height: metrics.heroTextSize)
        }
        if catalog.isLoaded, catalog.items.count > 1 {
          segments
            .padding(.horizontal, -screenInset)
        }
        if catalog.folderLoaded, catalog.folderItems.count > 1 { orderMenu }
      }
    } content: {
      folderContent
    }
  }

  private var segments: some View {
    BookmarkFolderSegments(folders: catalog.items, selected: catalog.selectedFolderId) { id in
      Task { await catalog.select(folderId: id) }
    }
  }

  /// A TV: «Смотреть позже» over «89 тайтлов», the order at the right end.
  private func headline(size: CGFloat) -> some View {
    HStack(alignment: .bottom, spacing: 40) {
      VStack(alignment: .leading, spacing: 6) {
        if catalog.isLoaded, let folder = catalog.selectedFolder {
          Text(verbatim: BookmarkFolderTitle.localized(folder.title))
            .font(.system(size: size, weight: .heavy))
            .foregroundStyle(Color.KinoPub.text)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .accessibilityAddTraits(.isHeader)
          Text("Bookmark_ItemsCount \(catalog.folderLoaded ? catalog.folderCount : Int(folder.count) ?? 0)")
            .font(.system(size: metrics.chipTextSize ?? 17, weight: .medium))
            .foregroundStyle(.white.opacity(0.7))
        } else {
          SkeletonBar(width: 480, height: size)
          SkeletonBar(width: 160, height: metrics.chipTextSize ?? 17)
        }
      }
      Spacer(minLength: 0)
      if catalog.folderLoaded, catalog.folderItems.count > 1 { orderMenu }
    }
    .padding(.horizontal, screenInset)
    // From any poster of the first row, up leads to the order at the far end.
    .focusGroup()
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
      if !metrics.showsWalls {
        header
          .padding(.horizontal, screenInset)
      }
      LazyVGrid(columns: PosterGrid.columns(sizeClass, metrics: metrics), spacing: PosterGrid.rowSpacing(sizeClass, metrics: metrics)) {
        ForEach(catalog.sortedItems) { item in
          if item.skeleton ?? false {
            ContentItemView(mediaItem: item, showsStatus: true)
          } else {
            NavigationLink(value: AppRoute.details(item)) {
              // A TV: the kind and what is watched, not «не начат» under every poster.
              ContentItemView(mediaItem: item, showsStatus: !metrics.showsWalls)
                .onButtonFocus { backdrop.show(URL(string: item.posters.medium)) }
            }
            .cardButtonStyle()
            .opensTitle(item.id)
            .accessibilityIdentifier("bookmarks.poster")
            .task { await catalog.loadMore(after: item) }
          }
        }
      }
      .padding(.horizontal, screenInset)
      .padding(.top, metrics.cardFocusRoom)
    }
  }

  /// «По порядку ▾  9 тайтлов»: the API has no date added, so only a local order.
  private var header: some View {
    HStack(alignment: .firstTextBaseline, spacing: 10) {
      orderMenu
      if catalog.folderLoaded {
        Text("Bookmark_ItemsCount \(catalog.folderCount)")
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
      .font(metrics.chipTextSize.map { .system(size: $0, weight: .semibold) }
            ?? (metrics.showsArtHeaders ? .subheadline.weight(.semibold) : .title3.weight(.bold)))
      .foregroundStyle(Color.KinoPub.text)
      .modifier(ControlGlass())
    }
    .accessibilityIdentifier("bookmarks.sort")
  }

  /// Until a poster has the focus the page takes the first title's colours.
  private func showFirstArt() {
    guard metrics.libraryTitleSize != nil, let first = catalog.sortedItems.first, first.skeleton != true else { return }
    backdrop.show(URL(string: first.posters.medium))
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
                  .foregroundStyle(isSelected ? Color.black.opacity(0.55) : Color.KinoPub.subtitle)
              }
              .foregroundStyle(isSelected ? Color.black : Color.KinoPub.text)
              .padding(.horizontal, metrics.chipPadding ?? 14)
              .frame(minHeight: metrics.chipHeight ?? 34)
              .background { if isSelected { Capsule().fill(Color.white) } }
              .contentShape(Capsule())
            }
            .chipButtonStyle()
            .accessibilityAddTraits(isSelected ? .isSelected : [])
            .accessibilityIdentifier("bookmarks.folder")
            .id(folder.id)
          }
        }
        .padding(3)
        .modifier(SwitchBacking())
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
