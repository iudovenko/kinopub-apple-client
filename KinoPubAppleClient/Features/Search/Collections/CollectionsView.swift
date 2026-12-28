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
  @Environment(\.chromeMetrics) private var metrics
  @Environment(\.screenInset) private var screenInset
  @State private var modelHolder: LazyModel<CollectionsModel>
  private var model: CollectionsModel { modelHolder.value }

  private let columns = [GridItem(.adaptive(minimum: 220), spacing: 16, alignment: .top)]

  init(model: @autoclosure @escaping () -> CollectionsModel) {
    _modelHolder = State(wrappedValue: LazyModel(model))
  }

  var body: some View {
    @Bindable var model = model
    Group {
      if metrics.wallTitleSize != nil {
        wall
      } else {
        page
      }
    }
    .navigationTitle("Collections_Title")
    .inlineNavigationTitle()
    // Not on a TV: there the field would be a screen of its own over a wall of a few dozen cards.
    .listSearchable(text: $model.query, prompt: Text("Collections_SearchPrompt"))
    .toolbar {
      if metrics.wallTitleSize == nil { ToolbarItem(placement: .primaryTrailing) { sortMenu } }
    }
    .task { model.start() }
  }

  /// A TV: «Подборки» in big letters with the order at the far end, then the 16:9 covers of Обзор's shelf with the
  /// name and the views under them, lifting in focus without a platter.
  private var wall: some View {
    WallPage(title: Text("Collections_Title")) {
      wallSortMenu
    } content: {
      switch model.phase {
      case .failed:
        ErrorStateView(message: network.isOnline ? "Error_Server" : "Error_Offline", identifier: "collections.error") { model.retry() }
          .frame(maxWidth: .infinity, minHeight: 400)
          .onReceive(NotificationCenter.default.publisher(for: .networkRestored)) { _ in model.retry() }
      case .loading, .loaded:
        if model.phase == .loaded && model.visibleItems.isEmpty {
          ContentUnavailableView("Collections_Empty", systemImage: "rectangle.stack")
            .frame(minHeight: 400)
            .accessibilityIdentifier("collections.empty")
        } else {
          // Four cards across, a shelf's gap between them, from margin to margin (430-wide cards made three columns
          // with 170 pt between them).
          let cardWidth = metrics.collectionGridCardWidth ?? metrics.collectionCardWidth ?? 430
          LazyVGrid(columns: Array(repeating: GridItem(.fixed(cardWidth), spacing: metrics.cardSpacing, alignment: .topLeading),
                                   count: metrics.collectionGridColumns),
                    alignment: .leading, spacing: metrics.cardSpacing) {
            if model.phase == .loading {
              ForEach(0..<8, id: \.self) { index in
                CollectionCaptionCard(collection: MediaCollection(id: -index, title: "Placeholder title"), width: cardWidth)
                  .skeleton(enabled: true)
              }
            } else {
              ForEach(model.visibleItems) { collection in
                NavigationLink(value: AppRoute.collection(collection)) {
                  CollectionCaptionCard(collection: collection, width: cardWidth)
                    .onAppear { model.loadMore(after: collection) }
                }
                .cardButtonStyle()
              }
            }
          }
          .padding(.horizontal, screenInset)
          .padding(.top, metrics.cardFocusRoom)
        }
      }
    }
  }

  private var wallSortMenu: some View {
    @Bindable var model = model
    return Menu {
      Picker("Sort_Title", selection: $model.sort) {
        ForEach(CollectionSort.allCases) { sort in
          Text(sort.label).tag(sort)
        }
      }
      Toggle("Sort_Descending", isOn: $model.descending)
    } label: {
      WallMenuLabel(title: model.sort.label)
    }
    .accessibilityIdentifier("collections.sort")
  }

  private var page: some View {
    @Bindable var model = model
    return Group {
      switch model.phase {
      case .failed:
        ErrorStateView(message: network.isOnline ? "Error_Server" : "Error_Offline", identifier: "collections.error") { model.retry() }
          .onReceive(NotificationCenter.default.publisher(for: .networkRestored)) { _ in model.retry() }
      case .loading:
        grid(skeleton: true)
      case .loaded:
        if model.visibleItems.isEmpty {
          ScrollView {
            ContentUnavailableView("Collections_Empty", systemImage: "rectangle.stack")
              .frame(minHeight: 300)
              .accessibilityIdentifier("collections.empty")
          }
          .refreshable { model.retry() }
        } else {
          grid(skeleton: false)
        }
      }
    }
    .background(Color.KinoPub.background)
  }

  private func grid(skeleton: Bool) -> some View {
    ScrollView {
      LazyVGrid(columns: columns, spacing: 16) {
        if skeleton {
          ForEach(0..<8, id: \.self) { index in
            CollectionCard(collection: MediaCollection(id: -index, title: "Placeholder title"), isSkeleton: true)
          }
        } else {
          ForEach(model.visibleItems) { collection in
            NavigationLink(value: AppRoute.collection(collection)) {
              CollectionCard(collection: collection)
                .onAppear { model.loadMore(after: collection) }
            }
            .cardButtonStyle()
          }
        }
      }
      // A TV runs under the overscan margin (`fullBleedContent`) and keeps the screen's margin at the sides.
      .padding(.vertical, 16)
      // Room for a TV's lifted card in the first row.
      .padding(.top, metrics.cardFocusRoom)
      .padding(.horizontal, metrics.fullBleedFeed ? screenInset : 16)
    }
    .fullBleedContent()
    .refreshable { model.retry() }
    .scrollDismissesKeyboard(.interactively)
  }

  private var sortMenu: some View {
    @Bindable var model = model
    return Menu {
      Picker("Sort_Title", selection: $model.sort) {
        ForEach(CollectionSort.allCases) { sort in
          Text(sort.label).tag(sort)
        }
      }
      Toggle("Sort_Descending", isOn: $model.descending)
    } label: {
      Image(systemName: "arrow.up.arrow.down")
    }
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
