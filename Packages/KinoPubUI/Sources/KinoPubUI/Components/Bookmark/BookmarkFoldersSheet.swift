//
//  BookmarkFoldersSheet.swift
//  KinoPubUI
//
//  Folder picker for "Add to Bookmarks…" from a poster's context menu: loads the folders by item id only,
//  toggles membership optimistically and rolls back on failure. The networking is injected as closures.
//

import SwiftUI
import KinoPubBackend

public struct BookmarkFoldersSheet: View {

  private let itemTitle: String
  private let folderTitle: (String) -> String
  private let load: @MainActor () async throws -> [BookmarkFolderMembership]
  private let toggle: @MainActor (Int, Bool) async throws -> Bool?

  @Environment(\.dismiss) private var dismiss
  @Environment(\.chromeMetrics) private var metrics
  @State private var folders: [BookmarkFolderMembership] = []
  @State private var isLoading = true
  @State private var loadFailed = false
  @State private var inFlight = Set<Int>()
  @State private var toggleFailed = false

  /// - Parameters:
  ///   - folderTitle: Localizes server folder names ("Movies" → "Фильмы").
  ///   - load: Every folder with the item's membership.
  ///   - toggle: Puts the item into a folder (true) or takes it out; returns the new membership when the server reports it.
  public init(itemTitle: String,
              folderTitle: @escaping (String) -> String = { $0 },
              load: @escaping @MainActor () async throws -> [BookmarkFolderMembership],
              toggle: @escaping @MainActor (Int, Bool) async throws -> Bool?) {
    self.itemTitle = itemTitle
    self.folderTitle = folderTitle
    self.load = load
    self.toggle = toggle
  }

  public var body: some View {
    NavigationStack {
      Group {
        if isLoading {
          ProgressView()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if loadFailed {
          ErrorStateView { Task { await reload() } }
        } else if folders.isEmpty {
          Text("Bookmark_NoFolders")
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
          list
        }
      }
      .navigationTitle(Text("Bookmark_MenuTitle"))
#if os(iOS)
      .navigationBarTitleDisplayMode(.inline)
#endif
      .toolbar {
        ToolbarItem(placement: .confirmationAction) {
          Button("Bookmark_Sheet_Done") { dismiss() }
        }
      }
    }
    .task { await reload() }
  }

  private var list: some View {
    List {
      Section {
        ForEach(folders) { folder in
          Button {
            toggleFolder(folder.id)
          } label: {
            HStack {
              Label(folderTitle(folder.title), systemImage: "folder")
                .foregroundStyle(Color.KinoPub.text)
              Spacer()
              if folder.isMember {
                Image(systemName: "checkmark")
                  .font(.body.weight(.semibold))
                  .foregroundStyle(metrics.markTint)
              }
            }
            .contentShape(Rectangle())
          }
          .disabled(inFlight.contains(folder.id))
          .accessibilityAddTraits(folder.isMember ? .isSelected : [])
        }
      } header: {
        Text(verbatim: itemTitle)
      } footer: {
        if toggleFailed {
          Text("Error_Generic")
            .foregroundStyle(Color.KinoPub.accentRed)
        }
      }
    }
  }

  private func reload() async {
    isLoading = folders.isEmpty
    loadFailed = false
    do {
      folders = try await load()
    } catch {
      loadFailed = !(error is CancellationError)
    }
    isLoading = false
  }

  private func toggleFolder(_ id: Int) {
    guard !inFlight.contains(id), let index = folders.firstIndex(where: { $0.id == id }) else { return }
    let wasMember = folders[index].isMember
    folders[index].isMember = !wasMember
    inFlight.insert(id)
    toggleFailed = false
    Task {
      defer { inFlight.remove(id) }
      do {
        if let serverState = try await toggle(id, !wasMember) { setMembership(id, serverState) }
      } catch {
        setMembership(id, wasMember)
        toggleFailed = true
      }
    }
  }

  private func setMembership(_ id: Int, _ isMember: Bool) {
    guard let index = folders.firstIndex(where: { $0.id == id }) else { return }
    folders[index].isMember = isMember
  }
}
