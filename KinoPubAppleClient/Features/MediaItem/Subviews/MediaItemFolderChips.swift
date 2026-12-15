//
//  MediaItemFolderChips.swift
//  KinoPubAppleClient
//

import SwiftUI
import KinoPubUI
import KinoPubBackend

/// Design A: the bookmark folders as glass chips under the actions; a tap puts the title in / takes it out of the
/// folder. Long lists stop after a few chips: «More…» opens the full folder menu (the round bookmark button).
struct MediaItemFolderChips: View {
  var model: MediaItemModel
  var limit: Int
  @Environment(NetworkMonitor.self) private var network: NetworkMonitor
  @State private var tapCount = 0
  @State private var showsAll = false

  private var folders: [BookmarkFolderMembership] {
    // Folders that hold the title first, so they stay visible when the list is cut.
    model.bookmarkFolders.filter(\.isMember) + model.bookmarkFolders.filter { !$0.isMember }
  }

  var body: some View {
    if model.bookmarkFoldersLoaded, !model.bookmarkFolders.isEmpty {
      let shown = showsAll ? folders : Array(folders.prefix(limit))
      ChipFlow(spacing: 8) {
        ForEach(shown) { folder in chip(folder) }
        if folders.count > shown.count {
          Button { showsAll = true } label: {
            Text("Bookmark_Chips_More")
              .font(.subheadline.weight(.semibold))
              .padding(.horizontal, 14)
              .frame(minHeight: 36)
          }
          .buttonStyle(.plain)
          .glassEffect(.regular.interactive(), in: Capsule())
          .accessibilityIdentifier("mediaItem.folderChips.more")
        }
      }
      .sensoryFeedback(.selection, trigger: tapCount)
      .accessibilityElement(children: .contain)
      .accessibilityLabel(Text("Bookmark_MenuTitle"))
      .accessibilityIdentifier("mediaItem.folderChips")
    }
  }

  private func chip(_ folder: BookmarkFolderMembership) -> some View {
    Button {
      tapCount += 1
      model.toggleBookmark(folderId: folder.id)
    } label: {
      HStack(spacing: 6) {
        Image(systemName: folder.isMember ? "checkmark" : "plus")
          .font(.caption.weight(.bold))
        Text(BookmarkFolderTitle.localized(folder.title))
          .font(.subheadline.weight(.semibold))
          .lineLimit(1)
      }
      .foregroundStyle(folder.isMember ? Color.black : Color.KinoPub.text)
      .padding(.horizontal, 14)
      .frame(minHeight: 36)
    }
    .buttonStyle(.plain)
    .glassEffect(folder.isMember ? .regular.tint(Color.KinoPub.accent).interactive() : .regular.interactive(),
                 in: Capsule())
    .disabled(!network.isOnline)
    .accessibilityValue(Text(folder.isMember ? "Bookmark_InFolder" : "Bookmark_NotInFolder"))
    .accessibilityAddTraits(folder.isMember ? .isSelected : [])
    .accessibilityIdentifier("mediaItem.folderChip")
  }
}
