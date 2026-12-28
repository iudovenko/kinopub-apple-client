//
//  SettingsView.swift
//  KinoPubAppleClient
//

import Foundation
import SwiftUI

#if os(macOS)
/// The Mac Settings window (docs/specs/mac.md §6): the same rows as Profile on iPhone / iPad, one tab per group.
/// The account tab comes with the «Аккаунт» row (step 11 of docs/specs/mac-architecture.md).
struct SettingsView: View {
  @EnvironmentObject var windowSettings: WindowSettings

  var body: some View {
    TabView {
      tab("Profile_Section_Watching", "play.rectangle") { PlaybackSettingsRows() }
      tab("Profile_Section_Downloads", "arrow.down.circle") { DownloadSettingsRows() }
      tab("Profile_Section_Home", "house") { HomeSettingsRows() }
      // What the server sends to this Mac (read-only, as in Profile).
      tab("Profile_Section_Device", "cpu") { DeviceSettingsRows(state: DeviceSync.shared.state) }
        .onAppear { DeviceSync.shared.refreshIfNeeded(service: AppContext.shared.deviceService) }
      tab("Settings_PlayerWindow", "macwindow") {
        SettingsToggle("AlwaysOnTop", isOn: $windowSettings.alwaysOnTop)
      }
    }
    .frame(width: 560)
    .tint(.white)
  }

  private func tab<Content: View>(_ title: LocalizedStringKey, _ icon: String,
                                  @ViewBuilder content: () -> Content) -> some View {
    SettingsGroup(title, content: content)
      .padding(24)
      .tabItem { Label(title, systemImage: icon) }
  }
}
#endif
