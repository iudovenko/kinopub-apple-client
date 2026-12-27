//
//  CollectionsView.swift
//  KinoPubAppleClient
//

import SwiftUI
import KinoPubUI
import KinoPubBackend

/// "All collections": searchable, sortable, paginated grid.
struct CollectionsView: View {

  @Environment(NetworkMonitor.self) var network: NetworkMonitor
  @State private var modelHolder: LazyModel<CollectionsModel>
  private var model: CollectionsModel { modelHolder.value }

  @Environment(\.chromeMetrics) private var metrics
  @Environment(\.screenInset) private var screenInset

  @FocusState private var focus: Int?
  /// The focus waits on a blank card: the first real one takes it over.
  @State private var waitsOnPlaceholder = false

  private var isWall: Bool { metrics.collectionCardWidth != nil }

  private var columns: [GridItem] {
    [GridItem(.adaptive(minimum: metrics.collectionCardWidth.map { $0 - 40 } ?? 220),
              spacing: isWall ? metrics.cardSpacing : 16, alignment: .top)]
  }

  init(model: @autoclosure @escaping () -> CollectionsModel) {
    _modelHolder = State(wrappedValue: LazyModel(model))
  }

  var body: some View {
    @Bindable var model = model
    Group {
      switch model.phase {
      case .failed:
        ErrorStateView(message: network.isOnline ? "Error_Server" : "Error_Offline", identifier: "collections.error") { model.retry() }
          .onReceive(NotificationCenter.default.publisher(for: .networkRestored)) { _ in model.retry() }
      case .loading, .loaded:
        // One branch for both: the page stays when the order changes, and with it the focus on the menu.
        if model.phase == .loaded, model.visibleItems.isEmpty {
          ScrollView {
            ContentUnavailableView("Collections_Empty", systemImage: "rectangle.stack")
              .frame(minHeight: 300)
              .accessibilityIdentifier("collections.empty")
          }
          .refreshable { model.retry() }
        } else {
          grid(skeleton: model.phase == .loading)
        }
      }
    }
    .background(Color.KinoPub.background)
    .navigationTitle("Collections_Title")
    .inlineNavigationTitle()
    // A TV's field would put a whole keyboard over the page.
    .listSearchable(text: $model.query, prompt: Text("Collections_SearchPrompt"))
    .toolbar {
      // Over a page's art the order is on the art itself.
      if !metrics.showsArtHeaders {
        ToolbarItem(placement: .primaryTrailing) {
          sortMenu { Image(systemName: "arrow.up.arrow.down") }
        }
      }
    }
    .task { model.start() }
    .onChange(of: focus) { _, id in
      if let id { waitsOnPlaceholder = id < 0 }
    }
    .onChange(of: model.phase) { _, phase in
      guard phase == .loaded, waitsOnPlaceholder, let first = model.visibleItems.first else { return }
      waitsOnPlaceholder = false
      Task { focus = first.id }
    }
  }

  private func grid(skeleton: Bool) -> some View {
    WallPage(title: Text("Collections_Title"), firstArt: URL(string: model.visibleItems.first?.posterURL ?? ""),
             art: model.visibleItems.first.flatMap { PageArt($0) }) {
      sortMenu { WallMenuLabel(title: model.sort.label) }
    } content: {
      LazyVGrid(columns: columns, spacing: isWall ? max(metrics.shelfSpacing, 20) : 16) {
        if skeleton {
          ForEach(0..<8, id: \.self) { index in
            // Takes the focus while the page loads and opens nothing.
            Button {} label: {
              CollectionCard(collection: MediaCollection(id: -1 - index, title: "Placeholder title"), isSkeleton: true)
            }
            .cardButtonStyle()
            .focused($focus, equals: -1 - index)
          }
        } else {
          ForEach(model.visibleItems) { collection in
            NavigationLink(value: AppRoute.collection(collection)) {
              CollectionCard(collection: collection)
                .showsArtInFocus(URL(string: collection.posterURL ?? ""))
                .onAppear { model.loadMore(after: collection) }
            }
            .cardButtonStyle()
            .opensCollection(collection.id)
            .focused($focus, equals: collection.id)
          }
        }
      }
      .padding(.horizontal, isWall ? screenInset : 16)
      .padding(.vertical, isWall ? metrics.cardFocusRoom : 16)
    }
    .pageRefreshable { model.retry() }
    .scrollDismissesKeyboard(.interactively)
  }

  private func sortMenu(@ViewBuilder label: () -> some View) -> some View {
    @Bindable var model = model
    return Menu {
      Picker("Sort_Title", selection: $model.sort) {
        ForEach(CollectionSort.allCases) { sort in
          Text(sort.label).tag(sort)
        }
      }
      Toggle("Sort_Descending", isOn: $model.descending)
    } label: {
      label()
    }
    .accessibilityIdentifier("collections.sort")
  }
}

extension CollectionSort {
  var label: LocalizedStringKey {
    switch self {
    case .updated: return "Sort_Updated"
    case .watchers: return "Sort_Watchers"
    case .views: return "Sort_Views"
    case .created: return "Sort_Created"
    case .title: return "Sort_ByTitle"
    }
  }
}

extension ItemsSort {
  var label: LocalizedStringKey {
    switch self {
    case .updated: return "Sort_Updated"
    case .created: return "Sort_Created"
    case .year: return "Sort_Year"
    case .rating: return "Sort_Rating"
    case .views: return "Sort_Views"
    case .watchers: return "Sort_Watchers"
    case .title: return "Sort_ByTitle"
    }
  }
}
