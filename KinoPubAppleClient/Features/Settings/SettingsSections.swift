//
//  SettingsSections.swift
//  KinoPubAppleClient
//
//  The settings rows, shared (docs/specs/mac-architecture.md §2.3): Profile on iPhone / iPad and the Mac Settings
//  window put the same rows into their own containers. The keys are the same, so a switch in one is the switch in
//  the other.
//

import SwiftUI
import KinoPubBackend
import KinoPubKit
import KinoPubUI

/// «Просмотр»: stream quality, autoplay, poster marks.
struct PlaybackSettingsRows: View {
  @AppStorage(StreamQualityPreference.defaultsKey) private var streamQuality = StreamQualityPreference.automatic
  @AppStorage(PlayerManager.autoplayDefaultsKey) private var autoplayNext = true
  @AppStorage(WatchStatusStore.enabledKey) private var showWatchStatus = true

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      Text("Profile_Row_Quality")
      Picker("Profile_StreamQuality", selection: $streamQuality) {
        ForEach(StreamQualityPreference.options, id: \.self) { height in
          if height == StreamQualityPreference.automatic {
            Text("Quality_Auto").tag(height)
          } else {
            Text(verbatim: DownloadQualityPreference.label(for: height)).tag(height)
          }
        }
      }
      .pickerStyle(.segmented)
      .labelsHidden()
      .accessibilityIdentifier("profile.streamQuality")
      Text("Profile_Row_QualityHint")
        .font(.footnote)
        .foregroundStyle(Color.KinoPub.subtitle)
    }
    .padding(.vertical, 14)
    SettingsDivider()
    SettingsToggle("Profile_Row_Autoplay", isOn: $autoplayNext)
    SettingsDivider()
    SettingsToggle("Profile_Row_Marks", isOn: $showWatchStatus)
      .accessibilityIdentifier("profile.showWatchStatus")
  }
}

/// «Загрузки»: default quality, Wi‑Fi only.
struct DownloadSettingsRows: View {
  @Environment(\.appContext) private var appContext
  @AppStorage(DownloadQualityPreference.defaultsKey) private var defaultQuality = DownloadQualityPreference.fallbackHeight
  @AppStorage(DownloadManager<DownloadMeta>.wifiOnlyDefaultsKey) private var wifiOnly = false

  var body: some View {
    HStack {
      Text("Profile_Row_DownloadQuality")
      Spacer(minLength: 8)
      Picker("Profile_Row_DownloadQuality", selection: $defaultQuality) {
        ForEach(DownloadQualityPreference.options, id: \.self) { height in
          Text(verbatim: DownloadQualityPreference.label(for: height)).tag(height)
        }
      }
      .labelsHidden()
      .tint(Color.KinoPub.subtitle)
    }
    .frame(minHeight: 52)
    SettingsDivider()
    SettingsToggle("Profile_Row_WiFi", isOn: wifiOnlyBinding)
  }

  /// Goes through the download manager: changing the policy restarts running transfers with the new flags.
  private var wifiOnlyBinding: Binding<Bool> {
    Binding(get: { wifiOnly }, set: { appContext.downloadManager.isWiFiOnly = $0 })
  }
}

/// «Главная»: the «Новые серии» shelf, the TV tab, hidden cards.
struct HomeSettingsRows: View {
  @AppStorage(AppFeatureFlags.showTVTabKey) private var showTVTab = false
  @AppStorage(AppFeatureFlags.showNewEpisodesKey) private var showNewEpisodes = true
  /// How many «Продолжить» cards are hidden on this device; the reset row is disabled at zero.
  @State private var hiddenCount = 0

  var body: some View {
    Group {
    SettingsToggle("Profile_Row_NewEpisodes", isOn: $showNewEpisodes)
      .accessibilityIdentifier("profile.showNewEpisodes")
    SettingsDivider()
    SettingsToggle("Profile_Row_TV", isOn: $showTVTab)
      .accessibilityIdentifier("profile.showTV")
    SettingsDivider()
    // The whole row is the button (a TV draws its focus platter around the row, like the toggles above).
    Button {
      UserDefaultsContinueHiddenStore().reset()
      NewEpisodesHidden.store().reset()
      hiddenCount = 0
      NotificationCenter.default.post(name: .continueHiddenChanged, object: nil)
    } label: {
      HStack {
        Text("Profile_Row_Hidden").foregroundStyle(Color.KinoPub.text)
        Spacer(minLength: 8)
        Group {
          if hiddenCount > 0 { Text("Profile_Row_HiddenRestore \(hiddenCount)") } else { Text("Profile_Row_HiddenNone") }
        }
        .font(hiddenCount > 0 ? .subheadline.weight(.semibold) : .body)
        .foregroundStyle(hiddenCount > 0 ? Color.KinoPub.text : Color.KinoPub.subtitle)
        .padding(.horizontal, hiddenCount > 0 ? 14 : 0)
        .frame(minHeight: 32)
        // Nothing hidden: plain grey «Нет», not a dead capsule.
        .background(Color.white.opacity(hiddenCount > 0 ? 0.12 : 0), in: Capsule())
      }
      .frame(minHeight: 52)
      .contentShape(Rectangle())
    }
    .settingsRowButtonStyle()
    .disabled(hiddenCount == 0)
    .accessibilityIdentifier("profile.resetContinueHidden")
    }
    .onAppear { hiddenCount = UserDefaultsContinueHiddenStore().marks().count + NewEpisodesHidden.store().marks().count }
  }
}

/// A titled group of rows on a dark card (the mockup's «ПРОСМОТР», «ЗАГРУЗКИ», …).
struct SettingsGroup<Content: View>: View {
  let title: LocalizedStringKey
  @ViewBuilder let content: Content

  init(_ title: LocalizedStringKey, @ViewBuilder content: () -> Content) {
    self.title = title
    self.content = content()
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      Text(title)
        .font(.footnote.weight(.bold))
        .textCase(.uppercase)
        .foregroundStyle(Color.KinoPub.subtitle)
        .padding(.leading, 6)
        .accessibilityAddTraits(.isHeader)
      VStack(alignment: .leading, spacing: 0) { content }
        .font(.body)
        .foregroundStyle(Color.KinoPub.text)
        .padding(.horizontal, 18)
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.white.opacity(0.06)) }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }
}

struct SettingsDivider: View {
  var body: some View { Rectangle().fill(Color.white.opacity(0.08)).frame(height: 0.5) }
}

/// A row with a switch; green is kept for switches.
struct SettingsToggle: View {
  let title: LocalizedStringKey
  @Binding var isOn: Bool

  init(_ title: LocalizedStringKey, isOn: Binding<Bool>) {
    self.title = title
    _isOn = isOn
  }

  var body: some View {
    Toggle(isOn: $isOn) {
      // Leading also when it wraps (a TV draws the toggle as a button and centres a two-line label).
      Text(title)
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    .switchTint(Color.KinoPub.accent)
      .frame(minHeight: 52)
  }
}
