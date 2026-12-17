//
//  Sidebar.swift
//  KinoPubAppleClient
//
//  Created by Kirill Kunst on 11.08.2023.
//

import Foundation
import SwiftUI
import KinoPubUI

#if os(macOS)
/// The Mac sidebar (docs/specs/mac.md §1): Главная, Обзор, ТВ behind its flag, «Библиотека» (Закладки, Загрузки with
/// the running count, История) and «Аккаунт» at the bottom, which opens Settings. System selection, no accent fill.
struct Sidebar: View {
  @Binding var selection: NavigationTabs
  /// Running downloads: the badge on «Загрузки».
  let activeDownloads: Int
  @AppStorage(AppFeatureFlags.showTVTabKey) private var showTVTab = false
  @Environment(\.openSettings) private var openSettings

  var body: some View {
    List(selection: selectionBinding) {
      row("Main", "house", .main)
      row("Tab_Discover", "square.grid.2x2", .search)
      if showTVTab { row("Tab_TV", "tv", .tv) }
      Section("Tab_Library") {
        row("Bookmarks", "bookmark", .bookmarks)
        row("Downloads", "arrow.down.circle", .downloads, badge: activeDownloads)
        row("History_Title", "clock.arrow.circlepath", .history)
      }
    }
    .safeAreaInset(edge: .bottom) { accountRow }
    .navigationSplitViewColumnWidth(min: 200, ideal: 232, max: 280)
    .accessibilityIdentifier("sidebar")
  }

  /// `List(selection:)` wants an optional: a click on empty space must not clear the section.
  private var selectionBinding: Binding<NavigationTabs?> {
    Binding(get: { selection }, set: { if let tab = $0 { selection = tab } })
  }

  /// The tag goes last: with `.badge` after it, «Загрузки» could not be selected (the row lost its tag).
  private func row(_ title: LocalizedStringKey, _ icon: String, _ tab: NavigationTabs, badge: Int = 0) -> some View {
    Label(title, systemImage: icon)
      .badge(badge)
      .accessibilityIdentifier("sidebar.\(tab)")
      .tag(tab)
  }

  private var accountRow: some View {
    Button { openSettings() } label: {
      Label("Sidebar_Account", systemImage: "person.crop.circle")
        .frame(maxWidth: .infinity, minHeight: 32, alignment: .leading)
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .padding(.horizontal, 16)
    .padding(.vertical, 10)
    .accessibilityIdentifier("sidebar.account")
  }
}
#endif
