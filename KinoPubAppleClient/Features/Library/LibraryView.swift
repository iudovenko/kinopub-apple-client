//
//  LibraryView.swift
//  KinoPubAppleClient
//
//  «Библиотека»: bookmarks and downloads behind one switch, as on the board. The two screens keep their own
//  content and toolbars; this one owns the navigation stack, the title and the switch, and keeps both models alive
//  so switching back and forth reloads nothing.
//

#if !os(tvOS)
// No downloads on a TV (docs/specs/tvos.md §1.9).
import SwiftUI
import KinoPubUI
import KinoPubBackend
import KinoPubKit

struct LibraryView: View {
  @Environment(NavigationState.self) private var navigationState: NavigationState
  @Environment(ErrorHandler.self) private var errorHandler: ErrorHandler
  @Environment(\.appContext) private var appContext
  @Environment(\.screenInset) private var screenInset

  @State private var bookmarksHolder: LazyModel<BookmarksCatalog>
  @State private var downloadsHolder: LazyModel<DownloadsCatalog>

  init(bookmarks: @autoclosure @escaping () -> BookmarksCatalog,
       downloads: @autoclosure @escaping () -> DownloadsCatalog) {
    _bookmarksHolder = State(wrappedValue: LazyModel(bookmarks))
    _downloadsHolder = State(wrappedValue: LazyModel(downloads))
  }

  var body: some View {
    @Bindable var navigationState = navigationState
    NavigationStack(path: $navigationState.bookmarksRoutes) {
      Group {
        switch navigationState.librarySegment {
        case .bookmarks:
          BookmarksView(catalog: bookmarksHolder.value, embedded: true)
        case .downloads:
          DownloadsView(catalog: downloadsHolder.value, embedded: true)
        }
      }
      .safeAreaBar(edge: .top, spacing: 0) {
        LibrarySegments(selected: $navigationState.librarySegment,
                        activeDownloads: downloadsHolder.value.activeDownloads.count)
          .padding(.horizontal, screenInset)
          .padding(.vertical, 6)
          .frame(maxWidth: .infinity, alignment: .leading)
      }
      .navigationTitle("Tab_Library")
      // The big title on the row of the toolbar buttons, as in the mockup (no empty bar above the content).
      .inlineLargeTitle()
      .background(Color.KinoPub.background)
      .appRouteDestinations(appContext: appContext, errorHandler: errorHandler)
    }
  }
}

/// «Закладки | Скачанное 2»: the app's capsule segments (white picked segment with black text). The number is
/// the downloads still running.
private struct LibrarySegments: View {
  @Binding var selected: LibrarySegment
  let activeDownloads: Int
  /// Phone: the two segments share the width (370 × 36), as in the mockup.
  @Environment(\.horizontalSizeClass) private var sizeClass

  var body: some View {
    HStack(spacing: 2) {
      segment(.bookmarks, title: "Bookmarks", identifier: "library.bookmarks")
      segment(.downloads, title: "Library_Downloaded", count: activeDownloads, identifier: "library.downloads")
    }
    .padding(3)
    .background(Color(white: 118 / 255).opacity(0.24), in: Capsule())
    .sensoryFeedback(.selection, trigger: selected)
  }

  private func segment(_ value: LibrarySegment, title: LocalizedStringKey, count: Int = 0,
                       identifier: String) -> some View {
    let isSelected = value == selected
    return Button {
      withAnimation(.snappy) { selected = value }
    } label: {
      HStack(spacing: 6) {
        Text(title)
          .font(.subheadline.weight(.semibold))
        if count > 0 {
          Text(verbatim: "\(count)")
            .font(.caption.weight(.bold))
            .foregroundStyle(isSelected ? Color.white : Color.black)
            .padding(.horizontal, 6)
            .frame(minWidth: 18, minHeight: 18)
            .background(Capsule().fill(isSelected ? Color.black : Color.white))
        }
      }
      .foregroundStyle(isSelected ? Color.black : Color.KinoPub.text)
      .padding(.horizontal, 16)
      .frame(maxWidth: sizeClass == .compact ? .infinity : nil, minHeight: sizeClass == .compact ? 30 : 34)
      .background { if isSelected { Capsule().fill(Color.white) } }
      .contentShape(Capsule())
    }
    .buttonStyle(.plain)
    .accessibilityAddTraits(isSelected ? .isSelected : [])
    .accessibilityIdentifier(identifier)
  }
}
#endif
