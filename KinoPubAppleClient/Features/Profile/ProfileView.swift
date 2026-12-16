//
//  SettingsView.swift
//  KinoPubAppleClient
//
//  Created by Kirill Kunst on 22.07.2023.
//
import SwiftUI
import KinoPubLogging
import KinoPubBackend
import KinoPubKit
import KinoPubUI

struct ProfileView: View {
  
  @Environment(NavigationState.self) var navigationState: NavigationState
  @Environment(ErrorHandler.self) var errorHandler: ErrorHandler
  @Environment(\.appContext) var appContext
  @State private var modelHolder: LazyModel<ProfileModel>
  private var model: ProfileModel { modelHolder.value }
  @State private var showLogoutAlert: Bool = false
  @State private var logExport = LogExportState()
  @State private var showClearLogs = false
  /// «3 дня · 1,4 МБ», read when the screen appears.
  @State private var logsSummary = ""
  /// How many «Продолжить» cards are hidden on this device; the reset row is disabled at zero.
  @State private var hiddenCount = UserDefaultsContinueHiddenStore().marks().count + NewEpisodesHidden.store().marks().count
  @AppStorage(DownloadQualityPreference.defaultsKey) private var defaultQuality = DownloadQualityPreference.fallbackHeight
  @AppStorage(StreamQualityPreference.defaultsKey) private var streamQuality = StreamQualityPreference.automatic
  @AppStorage(PlayerManager.autoplayDefaultsKey) private var autoplayNext = true
  @AppStorage(AppFeatureFlags.showTVTabKey) private var showTVTab = false
  @AppStorage(AppFeatureFlags.showNewEpisodesKey) private var showNewEpisodes = true
  @AppStorage(WatchStatusStore.enabledKey) private var showWatchStatus = true
  @AppStorage(DownloadManager<DownloadMeta>.wifiOnlyDefaultsKey) private var wifiOnly = false
    
  init(model: @autoclosure @escaping () -> ProfileModel) {
    _modelHolder = State(wrappedValue: LazyModel(model))
  }
  
  @Environment(\.horizontalSizeClass) private var sizeClass

  var body: some View {
    @Bindable var errorHandler = errorHandler
    @Bindable var navigationState = navigationState
    NavigationStack(path: $navigationState.profileRoutes) {
      ScrollView {
        VStack(alignment: .leading, spacing: 26) {
          header
          // As in the mockup: two columns of groups on an iPad, one on a phone.
          if sizeClass == .regular {
            HStack(alignment: .top, spacing: 24) {
              VStack(alignment: .leading, spacing: 26) { watchingGroup; downloadsGroup }
              VStack(alignment: .leading, spacing: 26) { homeGroup; appGroup }
            }
          } else {
            VStack(alignment: .leading, spacing: 26) { watchingGroup; downloadsGroup; homeGroup; appGroup }
          }
        }
        .padding(.horizontal, sizeClass == .regular ? 32 : 16)
        .padding(.top, 8)
        .padding(.bottom, 32)
        .frame(maxWidth: 1100, alignment: .leading)
        .frame(maxWidth: .infinity)
      }
      .background(Color.KinoPub.background)
      .navigationTitle("Profile")
#if os(iOS)
      // Phone: a big title like the other tabs; iPad keeps the small one over its two columns.
      .navigationBarTitleDisplayMode(sizeClass == .compact ? .large : .inline)
#endif
      // A popover at the button on an iPad, a sheet on a phone. Logging out keeps the downloads (only the token goes).
      .confirmationDialog("Profile_Logout_Title", isPresented: $showLogoutAlert, titleVisibility: .visible) {
        Button("Profile_Logout_Confirm", role: .destructive) { model.logout() }
        Button("Cancel", role: .cancel) { }
      } message: {
        Text("Profile_Logout_Message")
      }
      .appRouteDestinations(appContext: appContext, errorHandler: errorHandler)
      .handleError(state: $errorHandler.state)
      .task { await model.loadIfNeeded() }
      .onAppear { hiddenCount = UserDefaultsContinueHiddenStore().marks().count + NewEpisodesHidden.store().marks().count }
      .refreshable { await model.reload() }
    }
  }

  // MARK: - Header

  /// Avatar, login and the subscription, «История просмотров» at the right; a compact error card when the server
  /// fails (the settings below stay usable).
  @ViewBuilder
  private var header: some View {
    if model.loadFailed {
      // The account card says the server is silent; the settings below still work. History needs the account.
      HStack(spacing: 14) {
        Image(systemName: "person.fill")
          .font(.system(size: 24))
          .foregroundStyle(Color.KinoPub.subtitle)
          .frame(width: 56, height: 56)
          .background(Color.white.opacity(0.08), in: Circle())
          .accessibilityHidden(true)
        VStack(alignment: .leading, spacing: 3) {
          Text("Profile").font(.title3.weight(.bold)).foregroundStyle(Color.KinoPub.text)
          Text("Profile_LoadFailed_Hint")
            .font(.subheadline)
            .foregroundStyle(Color.KinoPub.subtitle)
            .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("profile.loadFailed")
        Spacer(minLength: 8)
        Button { model.fetch() } label: {
          Label("Error_Retry", systemImage: "arrow.clockwise").font(.headline).foregroundStyle(Color.black)
        }
        .buttonStyle(.glassProminent)
        .tint(Color.white)
        .accessibilityIdentifier("profile.loadFailed.retry")
      }
      .padding(16)
      .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    } else if sizeClass == .compact {
      // iPhone: the account, then «История просмотров ›» as a plain row (docs/specs/iphone.md).
      VStack(alignment: .leading, spacing: 14) {
        account
        historyRow
      }
    } else {
      ViewThatFits(in: .horizontal) {
        HStack(alignment: .center, spacing: 16) {
          account
          Spacer(minLength: 12)
          historyButton
        }
        VStack(alignment: .leading, spacing: 14) {
          account
          historyButton
        }
      }
    }
  }

  private var account: some View {
    HStack(spacing: 16) {
      // A grey gradient circle with an outlined person, as in the mockup.
      Image(systemName: "person")
        .font(.system(size: 30, weight: .regular))
        .foregroundStyle(Color.KinoPub.text)
        .frame(width: 72, height: 72)
        .background(LinearGradient(colors: [Color(red: 0.29, green: 0.29, blue: 0.31), Color(red: 0.165, green: 0.165, blue: 0.18)],
                                   startPoint: .top, endPoint: .bottom), in: Circle())
        .accessibilityHidden(true)
      VStack(alignment: .leading, spacing: 3) {
        Text(model.userData.username)
          .font(.title.weight(.heavy))
          .foregroundStyle(Color.KinoPub.text)
          .lineLimit(1)
          .minimumScaleFactor(0.7)
        Text(subscriptionText)
          .font(.subheadline)
          .foregroundStyle(Color.KinoPub.subtitle)
      }
    }
    .skeleton(enabled: model.userData.skeleton ?? false)
    .accessibilityElement(children: .combine)
  }

  private var historyRow: some View {
    NavigationLink(value: AppRoute.history) {
      HStack {
        Text("Profile_History_Button").foregroundStyle(Color.KinoPub.text)
        Spacer(minLength: 8)
        Image(systemName: "chevron.right")
          .font(.footnote.weight(.semibold))
          .foregroundStyle(Color.KinoPub.subtitle)
      }
      .padding(.horizontal, 16)
      .frame(minHeight: 52)
      .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .accessibilityIdentifier("profile.history")
  }

  private var historyButton: some View {
    NavigationLink(value: AppRoute.history) {
      Text("Profile_History_Button")
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(Color.KinoPub.text)
        .padding(.horizontal, 16)
        .frame(minHeight: 40)
        .glassEffect(.regular.interactive(), in: Capsule())
    }
    .buttonStyle(.plain)
    .accessibilityIdentifier("profile.history")
  }

  // MARK: - Groups

  private var watchingGroup: some View {
    SettingsGroup("Profile_Section_Watching") {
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

  private var downloadsGroup: some View {
    SettingsGroup("Profile_Section_Downloads") {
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
  }

  private var homeGroup: some View {
    SettingsGroup("Profile_Section_Home") {
      SettingsToggle("Profile_Row_NewEpisodes", isOn: $showNewEpisodes)
        .accessibilityIdentifier("profile.showNewEpisodes")
      SettingsDivider()
      SettingsToggle("Profile_Row_TV", isOn: $showTVTab)
        .accessibilityIdentifier("profile.showTV")
      SettingsDivider()
      HStack {
        Text("Profile_Row_Hidden")
        Spacer(minLength: 8)
        Button {
          UserDefaultsContinueHiddenStore().reset()
          NewEpisodesHidden.store().reset()
          hiddenCount = 0
          NotificationCenter.default.post(name: .continueHiddenChanged, object: nil)
        } label: {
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
        .buttonStyle(.plain)
        .disabled(hiddenCount == 0)
        .accessibilityIdentifier("profile.resetContinueHidden")
      }
      .frame(minHeight: 52)
    }
  }

  private var appGroup: some View {
    VStack(alignment: .leading, spacing: 8) {
      SettingsGroup("Profile_Section_App") {
#if os(iOS)
        // The app language is a per-app system setting since iOS 16: open Settings instead of restarting the app.
        Button {
          if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
        } label: {
          HStack {
            Text("Language").foregroundStyle(Color.KinoPub.text)
            Spacer(minLength: 8)
            HStack(spacing: 4) {
              Text(verbatim: currentLanguageName)
              Image(systemName: "arrow.up.forward")
                .font(.caption.weight(.semibold))
                .accessibilityHidden(true)
            }
            .foregroundStyle(Color.KinoPub.subtitle)
          }
          .frame(minHeight: 52)
          .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        SettingsDivider()
#endif
        logsRow
        SettingsDivider()
        // No skeleton: logging out must work even when the profile failed to load.
        Button {
          showLogoutAlert = true
        } label: {
          Text("Profile_Row_Logout")
            .foregroundStyle(Color.KinoPub.accentRed)
            .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("profile.logout")
      }
      Text(verbatim: "KinoPub \(Bundle.main.appVersionLong)")
        .font(.footnote)
        .foregroundStyle(Color.KinoPub.subtitle)
        .padding(.leading, 6)
    }
  }

  /// «Отправить логи   3 дня · 1,4 МБ ⇪»: builds the file and opens the share sheet; the long press clears the journal.
  private var logsRow: some View {
    Button {
      logExport.prepare()
    } label: {
      HStack {
        Text("Profile_Row_Logs").foregroundStyle(Color.KinoPub.text)
        Spacer(minLength: 8)
        HStack(spacing: 6) {
          Text(verbatim: logsSummary)
          if logExport.isPreparing {
            ProgressView().controlSize(.small)
          } else {
            Image(systemName: "square.and.arrow.up")
              .font(.caption.weight(.semibold))
              .accessibilityHidden(true)
          }
        }
        .foregroundStyle(Color.KinoPub.subtitle)
      }
      .frame(minHeight: 52)
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .disabled(logExport.isPreparing)
    .accessibilityIdentifier("profile.exportLogs")
    .contextMenu {
      Button(role: .destructive) { showClearLogs = true } label: {
        Label("Profile_Logs_Clear", systemImage: "trash")
      }
      .disabled(Journal.size() == 0)
    }
    .logExportPresentation(logExport)
    .confirmationDialog("Profile_Logs_ClearTitle", isPresented: $showClearLogs, titleVisibility: .visible) {
      Button("Profile_Logs_ClearConfirm", role: .destructive) {
        Journal.clear()
        logsSummary = LogExport.summary()
      }
      Button("Cancel", role: .cancel) {}
    } message: {
      Text("Profile_Logs_ClearMessage")
    }
    .onAppear { logsSummary = LogExport.summary() }
    .onChange(of: logExport.file?.id) { logsSummary = LogExport.summary() }
  }

  /// "62 days left · until 15 February 2027" (whole days, rounded down).
  private var subscriptionText: String {
    let subscription = model.userData.subscription
    guard let period = SubscriptionPeriod(days: subscription.days, isActive: subscription.active) else {
      return String(localized: "Profile_SubscriptionInactive")
    }
    let until = String(localized: "Profile_SubscriptionUntil \(period.formattedEndDate())")
    guard period.daysLeft > 0 else { return until }
    return "\(String(localized: "Profile_SubscriptionDaysLeft \(period.daysLeft)")) · \(until)"
  }

  /// Goes through the download manager: changing the policy restarts running transfers with the new flags.
  private var wifiOnlyBinding: Binding<Bool> {
    Binding(get: { wifiOnly }, set: { appContext.downloadManager.isWiFiOnly = $0 })
  }

  /// Name of the language the app runs in, in that language's own locale ("Русский", "English").
  private var currentLanguageName: String {
    let code = Bundle.main.preferredLocalizations.first ?? Locale.current.language.languageCode?.identifier ?? "en"
    let name = Locale(identifier: code).localizedString(forLanguageCode: code) ?? code
    return name.prefix(1).uppercased() + name.dropFirst()
  }
}

/// A titled group of rows on a dark card (the mockup's «ПРОСМОТР», «ЗАГРУЗКИ», …).
private struct SettingsGroup<Content: View>: View {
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
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.white.opacity(0.06)))
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }
}

private struct SettingsDivider: View {
  var body: some View { Rectangle().fill(Color.white.opacity(0.08)).frame(height: 0.5) }
}

/// A row with a switch; green is kept for switches.
private struct SettingsToggle: View {
  let title: LocalizedStringKey
  @Binding var isOn: Bool

  init(_ title: LocalizedStringKey, isOn: Binding<Bool>) {
    self.title = title
    _isOn = isOn
  }

  var body: some View {
    Toggle(title, isOn: $isOn)
      .tint(Color.KinoPub.accent)
      .frame(minHeight: 52)
  }
}

struct ProfileView_Previews: PreviewProvider {
  static var previews: some View {
    ProfileView(model: ProfileModel(userService: UserServiceMock(),
                                    errorHandler: ErrorHandler(),
                                    authState: AuthState(authService: AuthorizationServiceMock(),
                                                         accessTokenService: AccessTokenServiceMock())))
  }
}
