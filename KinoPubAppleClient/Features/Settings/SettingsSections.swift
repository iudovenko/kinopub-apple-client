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

/// «Просмотр»: stream quality, autoplay, poster marks, episode air dates.
struct PlaybackSettingsRows: View {
  @AppStorage(StreamQualityPreference.defaultsKey) private var streamQuality = StreamQualityPreference.automatic
  @AppStorage(PlayerManager.autoplayDefaultsKey) private var autoplayNext = true
  @AppStorage(WatchStatusStore.enabledKey) private var showWatchStatus = true
  /// TVmaze's dates (docs/specs/tvos-1.3.md §17): on until turned off; off means no request at all.
  @AppStorage(EpisodeScheduleLoader.enabledKey) private var showsSchedule = true
  @Environment(\.chromeMetrics) private var metrics

  var body: some View {
    if metrics.settingsRowsShareCard { qualitySegments } else { qualityMenu }
    SettingsDivider()
    SettingsToggle("Profile_Row_Autoplay", isOn: $autoplayNext)
    SettingsDivider()
    SettingsToggle("Profile_Row_Marks", isOn: $showWatchStatus)
      .accessibilityIdentifier("profile.showWatchStatus")
    SettingsDivider()
    scheduleToggle
  }

  /// The switch and what it sends where, right under it.
  private var scheduleToggle: some View {
    VStack(alignment: .leading, spacing: 4) {
      SettingsToggle("Profile_Row_EpisodeSchedule", isOn: $showsSchedule)
        .accessibilityIdentifier("profile.episodeSchedule")
      Text("Profile_Row_EpisodeScheduleHint")
        .font(.footnote)
        .foregroundStyle(Color.KinoPub.subtitle)
        .fixedSize(horizontal: false, vertical: true)
        // Under the row's text, as the groups' footers (a TV's rows have their own platters, their text inset).
        .padding(.leading, metrics.settingsRowsShareCard ? 0 : 28)
        .padding(.bottom, 10)
    }
    .onChange(of: showsSchedule) { _, on in
      if !on { Task { await EpisodeScheduleLoader.shared.clear() } }
    }
  }

  private var qualitySegments: some View {
    VStack(alignment: .leading, spacing: 10) {
      Text("Profile_Row_Quality")
      qualityPicker
        .pickerStyle(.segmented)
        .labelsHidden()
        .accessibilityIdentifier("profile.streamQuality")
      Text("Profile_Row_QualityHint")
        .font(.footnote)
        .foregroundStyle(Color.KinoPub.subtitle)
    }
    .padding(.vertical, 14)
  }

  /// The quality as a row like the others, with the choice in a menu.
  private var qualityMenu: some View {
    Menu {
      qualityPicker.pickerStyle(.inline)
    } label: {
      HStack(spacing: 16) {
        Text("Profile_Row_Quality").foregroundStyle(Color.KinoPub.text)
        Spacer(minLength: 8)
        HStack(spacing: 10) {
          qualityTitle(streamQuality)
          Image(systemName: "chevron.up.chevron.down").imageScale(.small).accessibilityHidden(true)
        }
        .foregroundStyle(Color.KinoPub.subtitle)
      }
    }
    .settingsRowButtonStyle()
    .accessibilityIdentifier("profile.streamQuality")
  }

  private var qualityPicker: some View {
    Picker("Profile_StreamQuality", selection: $streamQuality) {
      ForEach(StreamQualityPreference.options, id: \.self) { height in
        qualityTitle(height).tag(height)
      }
    }
  }

  private func qualityTitle(_ height: Int) -> Text {
    height == StreamQualityPreference.automatic
      ? Text("Quality_Auto") : Text(verbatim: DownloadQualityPreference.label(for: height))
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
  /// How many «Продолжить» cards are hidden on this device; the reset row is disabled at zero (a TV keeps it
  /// focusable, as its other info rows: a dead row the remote jumps over read as broken, and scrolling stopped short).
  @State private var hiddenCount = 0
  @Environment(\.chromeMetrics) private var metrics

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
    .disabled(hiddenCount == 0 && metrics.settingsRowsShareCard)
    .accessibilityIdentifier("profile.resetContinueHidden")
    }
    .onAppear { hiddenCount = UserDefaultsContinueHiddenStore().marks().count + NewEpisodesHidden.store().marks().count }
  }
}

/// «Устройство»: what the server sends to this device (Profile; read-only, changed in the account on the site).
struct DeviceSettingsRows: View {
  let state: DeviceSync.State

  var body: some View {
    switch state {
    case .loaded(let device):
      DeviceInfoRow("Profile_Device_Model", value: Text(verbatim: device.model))
        .accessibilityIdentifier("profile.device.model")
      SettingsDivider()
      DeviceInfoRow("Profile_Device_Codecs", value: Text(verbatim: device.server.hevc ? "H.264 · HEVC" : "H.264"),
                    capable: device.capabilities.hevc && !device.server.hevc)
        .accessibilityIdentifier("profile.device.codecs")
      SettingsDivider()
      DeviceInfoRow("Profile_Device_4K", value: onOff(device.server.uhd), capable: device.capabilities.uhd && !device.server.uhd)
        .accessibilityIdentifier("profile.device.uhd")
      SettingsDivider()
      DeviceInfoRow("Profile_Device_HDR", value: onOff(device.server.hdr), capable: device.capabilities.hdr && !device.server.hdr)
        .accessibilityIdentifier("profile.device.hdr")
    case .unavailable:
      DeviceInfoRow("Profile_Device_Unavailable", value: nil)
        .accessibilityIdentifier("profile.device.state")
    case .idle, .loading:
      HStack {
        Text("Profile_Device_Model").foregroundStyle(Color.KinoPub.text)
        Spacer(minLength: 8)
        ProgressView().controlSize(.small)
      }
      .frame(minHeight: 52)
      .settingsInfoRow()
    }
  }

  /// The words of the switches beside it («Вкл.» / «Выкл.»).
  private func onOff(_ on: Bool) -> Text { on ? Text("Settings_On") : Text("Settings_Off") }
}

/// A title and its value; «Устройство умеет» under the value when the device could have more.
struct DeviceInfoRow: View {
  let title: LocalizedStringKey
  let value: Text?
  var capable = false

  init(_ title: LocalizedStringKey, value: Text?, capable: Bool = false) {
    self.title = title
    self.value = value
    self.capable = capable
  }

  var body: some View {
    HStack(spacing: 16) {
      Text(title).foregroundStyle(value == nil ? Color.KinoPub.subtitle : Color.KinoPub.text)
      Spacer(minLength: 8)
      VStack(alignment: .trailing, spacing: 2) {
        value?.foregroundStyle(Color.KinoPub.subtitle)
        if capable {
          Text("Profile_Device_Capable")
            .font(.footnote)
            .foregroundStyle(Color.KinoPub.subtitle)
        }
      }
      .multilineTextAlignment(.trailing)
    }
    .frame(minHeight: 52)
    .contentShape(Rectangle())
    .settingsInfoRow()
  }
}

/// A titled group of rows on a dark card (the mockup's «ПРОСМОТР», «ЗАГРУЗКИ», …).
struct SettingsGroup<Content: View>: View {
  let title: LocalizedStringKey
  @ViewBuilder let content: Content
  @Environment(\.chromeMetrics) private var metrics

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
        .padding(.leading, metrics.settingsRowsShareCard ? 6 : 28)  // over the text of the rows
        .accessibilityAddTraits(.isHeader)
      if metrics.settingsRowsShareCard {
        rows(spacing: 0)
          .padding(.horizontal, 18)
          .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
          .overlay { RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.white.opacity(0.06)) }
      } else {
        rows(spacing: 14)
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }

  private func rows(spacing: CGFloat) -> some View {
    VStack(alignment: .leading, spacing: spacing) { content }
      .font(.body)
      .foregroundStyle(Color.KinoPub.text)
  }
}

/// The hairline between rows of one card; rows on their own platters need none.
struct SettingsDivider: View {
  @Environment(\.chromeMetrics) private var metrics

  var body: some View {
    if metrics.settingsRowsShareCard { Rectangle().fill(Color.white.opacity(0.08)).frame(height: 0.5) }
  }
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
    .settingsToggleStyle(on: Text("Settings_On"), off: Text("Settings_Off"))
      .frame(minHeight: 52)
  }
}
