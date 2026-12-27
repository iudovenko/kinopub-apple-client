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
  @Environment(\.chromeMetrics) private var metrics
  /// Downloads being picked for deletion: the bar is theirs.
  @State private var isPicking = false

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
          DownloadsView(catalog: downloadsHolder.value, embedded: true, isPicking: $isPicking)
        }
      }
      .modifier(LibraryBar(isOnArt: metrics.showsArtHeaders, isHidden: isPicking) {
        LibrarySegments(selected: $navigationState.librarySegment,
                        activeDownloads: downloadsHolder.value.activeDownloads.count)
      })
      .navigationTitle("Tab_Library")
      .background { PageBackground() }
      .appRouteDestinations(appContext: appContext, errorHandler: errorHandler)
    }
  }
}

/// The switch: in the bar over a page's art on a phone; under the bar on an iPad, whose tabs take the bar (the system hid
/// the switch there); else a row of its own under the big title.
private struct LibraryBar<Segments: View>: ViewModifier {
  let isOnArt: Bool
  let isHidden: Bool
  @ViewBuilder let segments: () -> Segments
  @Environment(\.screenInset) private var screenInset
  @Environment(\.horizontalSizeClass) private var sizeClass

  func body(content: Content) -> some View {
    if isOnArt, sizeClass == .compact {
      content
        .inlineNavigationTitle()
        .toolbar {
          if !isHidden {
            ToolbarItem(placement: .principal) { segments() }
              .plainBarItem()
          }
        }
    } else if isOnArt {
      content
        .inlineNavigationTitle()
        .safeAreaBar(edge: .top, spacing: 0) {
          if !isHidden {
            segments()
              .padding(.horizontal, screenInset)
              .padding(.vertical, 6)
              .frame(maxWidth: .infinity, alignment: .leading)
          }
        }
    } else {
      content
        .safeAreaBar(edge: .top, spacing: 0) {
          segments()
            .padding(.horizontal, screenInset)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        // The big title on the row of the toolbar buttons, as in the mockup (no empty bar above the content).
        .inlineLargeTitle()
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
  @Environment(\.chromeMetrics) private var metrics
  private var isStretched: Bool { sizeClass == .compact && !metrics.showsArtHeaders }

  var body: some View {
    HStack(spacing: 2) {
      segment(.bookmarks, title: "Bookmarks", identifier: "library.bookmarks")
      segment(.downloads, title: "Library_Downloaded", count: activeDownloads, identifier: "library.downloads")
    }
    .padding(3)
    .modifier(SwitchBacking())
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
          .lineLimit(1)
          .fixedSize()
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
      .padding(.horizontal, 14)
      .frame(maxWidth: isStretched ? .infinity : nil, minHeight: isStretched ? 30 : 36)
      .background { if isSelected { Capsule().fill(Color.white) } }
      .contentShape(Capsule())
    }
    .buttonStyle(.plain)
    .accessibilityAddTraits(isSelected ? .isSelected : [])
    .accessibilityIdentifier(identifier)
  }
}
#endif
