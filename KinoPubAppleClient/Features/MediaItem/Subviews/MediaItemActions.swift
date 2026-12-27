//
//  MediaItemActions.swift
//  KinoPubAppleClient
//
//  The title page's actions, shared by the iPhone / iPad card and the Apple TV header (docs/specs/tvos.md §1.4):
//  the white «Смотреть / Продолжить» button and the bookmarks menu. Each caller passes its sizes.
//

import SwiftUI
import KinoPubUI
import KinoPubBackend

/// Sizes of the shared title actions, chosen by the screen that shows them.
struct MediaItemActionStyle {
  var labelFont: Font
  /// Icon area of a round button.
  var iconSide: CGFloat
  var controlSize: ControlSize
  /// The primary button fills its row (phone).
  var fillsWidth: Bool
  /// Labels keep their natural width (iPad's one row of actions).
  var sizesToFit: Bool
}

/// «Смотреть», «Продолжить: С2 · Э4», «Видео пока нет» or a loading placeholder of the same size.
struct MediaItemPrimaryButton: View {
  var model: MediaItemModel
  /// The spelled-out episode or the short code; nil picks what fits.
  var long: Bool?
  var style: MediaItemActionStyle
  var onPlayFromStart: (any PlayableItem) -> Void
  var onPrimaryVisible: (Bool) -> Void = { _ in }
  /// Just «Продолжить»: the episode is named under the buttons.
  var hidesEpisode = false

  private var isSkeleton: Bool { !model.itemLoaded }
  private var hasNoVideo: Bool { !isSkeleton && model.playbackTarget == nil }

  var body: some View {
    let target = model.playbackTarget
    Group {
      if let target {
        PlayerLink(item: target.item, start: target.kind == .resume ? .resume : .beginning) {
          primaryLabel(for: target, long: long)
        }
        .contextMenu {
          if target.kind == .resume {
            Button {
              onPlayFromStart(target.item)
            } label: {
              Label("MediaItem_PlayFromStart", systemImage: "arrow.counterclockwise")
            }
          }
        }
      } else if hasNoVideo {
        noVideoLabel
      } else {
        // Loading: same size as the real button.
        Button {} label: { primaryLabel(for: nil, long: long) }
          .disabled(true)
      }
    }
    .buttonStyle(.glassProminent)
    .tint(Color.white)
    .controlSize(style.controlSize)
    .skeleton(enabled: isSkeleton)
    .accessibilityIdentifier("mediaItem.primary")
    .onScrollVisibilityChange(threshold: 0.2) { onPrimaryVisible($0) }
  }

  /// «Видео пока нет» on a dim capsule: not a button, nothing to press.
  private var noVideoLabel: some View {
    Label("MediaItem_NoVideo", systemImage: "clock")
      .font(.headline)
      .foregroundStyle(Color.white.opacity(0.55))
      .padding(.horizontal, 20)
      .frame(minHeight: 50)
      .frame(maxWidth: style.fillsWidth ? .infinity : nil)
      .background(Color.white.opacity(0.12), in: Capsule())
      .accessibilityElement(children: .combine)
      .accessibilityIdentifier("title.noVideo")
  }

  private func primaryLabel(for target: PlaybackTarget?, long: Bool?) -> some View {
    Label {
      if hidesEpisode {
        Text(target?.kind == .resume ? "Continue_Resume" : "Watch")
          .lineLimit(1)
          .minimumScaleFactor(0.8)
      } else if style.fillsWidth {
        // «Продолжить: С2 · Э4»: the short form always, as in the phone mockup.
        Text(MediaItemDescriptionCard.primaryTitle(for: target))
          .lineLimit(1)
          .minimumScaleFactor(0.8)
      } else if let long {
        Text(MediaItemDescriptionCard.primaryTitle(for: target, long: long))
          .lineLimit(1)
      } else {
        ViewThatFits(in: .horizontal) {
          Text(MediaItemDescriptionCard.primaryTitle(for: target, long: true))
            .lineLimit(1)
          Text(MediaItemDescriptionCard.primaryTitle(for: target))
            .lineLimit(1)
            .minimumScaleFactor(0.8)
        }
      }
    } icon: {
      Image(systemName: "play.fill")
    }
    .font(style.labelFont)
    .foregroundStyle(Color.black)
    .padding(.horizontal, 6)
    .frame(maxWidth: style.fillsWidth ? .infinity : nil)
    .fixedSize(horizontal: style.sizesToFit, vertical: false)
    // VoiceOver reads «Продолжить: сезон 1, серия 6» instead of the abbreviated «С1 · Э6».
    .accessibilityLabel(Text(MediaItemDescriptionCard.primaryTitle(for: target, spoken: true)))
  }
}

/// A round «+» beside «Смотреть» that puts the title into «Смотреть позже»; once it is there, a check mark on a light
/// plate.
struct MediaItemWatchLaterButton: View {
  var model: MediaItemModel
  /// Icon area.
  var side: CGFloat
  @Environment(NetworkMonitor.self) private var network: NetworkMonitor

  var body: some View {
    let isAdded = model.isInWatchLater
    let title: LocalizedStringKey = isAdded ? "WatchLater_Added" : "WatchLater_Title"
    Button { model.toggleWatchLater() } label: {
      Label(title, systemImage: isAdded ? "checkmark" : "plus")
        .labelStyle(.iconOnly)
        .contentTransition(.symbolEffect(.replace))
        .font(.body.weight(.semibold))
        .frame(width: side, height: side)
    }
    .actionPlate(round: true, height: 66) {
      $0.buttonStyle(.glass(isAdded ? .regular.tint(Color.white.opacity(0.35)) : .regular))
    }
    .disabled(!model.itemLoaded || !model.bookmarkFoldersLoaded || !network.isOnline)
    .sensoryFeedback(.selection, trigger: isAdded)
    .help(Text(title))
    .accessibilityAddTraits(isAdded ? .isSelected : [])
    .accessibilityIdentifier("title.watchLater")
  }
}

/// «Папки закладок ›» inside «···»: the person's other folders; «Смотреть позже» has the button.
struct MediaItemFoldersMenu: View {
  var model: MediaItemModel

  var body: some View {
    let folders = model.bookmarkFolders.filter { $0.id != model.watchLaterFolder?.id }
    if !folders.isEmpty {
      Menu {
        ForEach(folders) { folder in
          Toggle(BookmarkFolderTitle.localized(folder.title),
                 isOn: Binding(get: { folder.isMember }, set: { _ in model.toggleBookmark(folderId: folder.id) }))
        }
      } label: {
        Label("Bookmark_MenuTitle", systemImage: folders.contains(where: \.isMember) ? "bookmark.fill" : "bookmark")
      }
      .keepsMenuOpenOnAction()
      .accessibilityIdentifier("mediaItem.bookmarks")
    }
  }
}

/// The bookmarks menu: a checkmark per folder, open while several are toggled; the capsule names the folder.
struct MediaItemBookmarkMenu: View {
  var model: MediaItemModel
  /// Round, icon only.
  var compact: Bool
  var style: MediaItemActionStyle
  @Environment(NetworkMonitor.self) private var network: NetworkMonitor
  /// Bumped on every folder tap (not on load / rollback) to drive the haptic.
  @State private var bookmarkTapCount: Int = 0

  private var isSkeleton: Bool { !model.itemLoaded }

  /// «Смотрю», «Смотрю +1» or «В закладки».
  private var bookmarkTitle: String {
    let members = model.bookmarkFolders.filter(\.isMember)
    guard let first = members.first else { return String(localized: "Bookmark_Add") }
    let name = BookmarkFolderTitle.localized(first.title)
    return members.count == 1 ? name : String(localized: "Bookmark_FolderAndMore \(name) \(members.count - 1)")
  }

  /// Folder picker in the spirit of Apple TV's "Add to Up Next": a checkmark per folder, the menu stays open so
  /// several folders can be toggled in a row. The capsule names the folder the title is in.
  var body: some View {
    let members = model.bookmarkFolders.filter(\.isMember)
    return Menu {
      if model.bookmarkFolders.isEmpty {
        Text("Bookmark_NoFolders")
      } else {
        Section("Bookmark_MenuTitle") {
          ForEach(model.bookmarkFolders) { folder in
            // `StringProtocol` init: folder titles come from the server (default folders localized like the Bookmarks tab).
            Toggle(BookmarkFolderTitle.localized(folder.title), isOn: Binding(get: { folder.isMember },
                                               set: { _ in
                                                 bookmarkTapCount += 1
                                                 model.toggleBookmark(folderId: folder.id)
                                               }))
          }
        }
      }
    } label: {
      HStack(spacing: 6) {
        Image(systemName: members.isEmpty ? "bookmark" : "bookmark.fill")
        if !compact {
          Text(verbatim: bookmarkTitle)
            .lineLimit(1)
            .fixedSize(horizontal: style.sizesToFit, vertical: false)
          Image(systemName: "chevron.down")
            .font(.caption.weight(.semibold))
        }
      }
      .font(.subheadline.weight(.semibold))
      .frame(minHeight: style.iconSide)
      .actionLabelColor(Color.KinoPub.text)
    }
    .menuStyle(.button)
    .actionPlate(round: compact, height: 66) {
      $0.buttonStyle(.glass)
        .buttonBorderShape(.capsule)
        .controlSize(style.controlSize)
        .tint(Color.KinoPub.text)
    }
    .keepsMenuOpenOnAction()
    .disabled(isSkeleton || !(model.bookmarkFoldersLoaded && network.isOnline))
    .help(Text(members.isEmpty ? "Bookmark_Add" : "Bookmark_Saved"))
    .accessibilityLabel(Text("Bookmark_Accessibility_Label"))
    .accessibilityValue(members.isEmpty ? Text("Bookmark_NotInFolders")
                        : Text(verbatim: members.map { BookmarkFolderTitle.localized($0.title) }.joined(separator: ", ")))
    .accessibilityHint(Text("Bookmark_Accessibility_Hint"))
    .accessibilityIdentifier("mediaItem.bookmarks")
    .sensoryFeedback(.selection, trigger: bookmarkTapCount)
  }
}
