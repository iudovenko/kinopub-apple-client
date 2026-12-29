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
    
  init(model: @autoclosure @escaping () -> ProfileModel) {
    _modelHolder = State(wrappedValue: LazyModel(model))
  }
  
  @Environment(\.horizontalSizeClass) private var sizeClass
  @Environment(\.chromeMetrics) private var metrics

  var body: some View {
    @Bindable var errorHandler = errorHandler
    @Bindable var navigationState = navigationState
    NavigationStack(path: $navigationState.profileRoutes) {
      Group {
        if let accountWidth = metrics.settingsAccountWidth { splitLayout(accountWidth) } else { stackedLayout }
      }
      .background(Color.KinoPub.background)
      .navigationTitle("Profile")
      // TV: the tab bar names the tab; the grey bar title is not shown (as on Обзор).
      .hidesNavigationBar(!metrics.tabRootShowsTitle)
#if os(iOS)
      // Phone: a big title like the other tabs; iPad keeps the small one over its two columns.
      .navigationBarTitleDisplayMode(sizeClass == .compact ? .large : .inline)
#endif
      // A popover at the button on an iPad, a sheet on a phone. Logging out keeps the downloads (only the token goes).
      .tint(Color.KinoPub.text)
      .confirmationDialog("Profile_Logout_Title", isPresented: $showLogoutAlert, titleVisibility: .visible) {
        Button("Profile_Logout_Confirm", role: .destructive) { model.logout() }
        Button("Cancel", role: .cancel) { }
      } message: {
        Text("Profile_Logout_Message")
      }
      .systemDialogTint()
      .appRouteDestinations(appContext: appContext, errorHandler: errorHandler)
      .handleError(state: $errorHandler.state)
      .task { await model.loadIfNeeded() }
      .refreshable { await model.reload() }
    }
  }

  // MARK: - Layouts

  private var stackedLayout: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 26) {
        header
        // As in the mockup: two columns of groups on an iPad, one on a phone.
        if sizeClass == .regular {
          HStack(alignment: .top, spacing: 24) {
            VStack(alignment: .leading, spacing: 26) {
              watchingGroup
              deviceGroup
              if PlatformChrome.supportsDownloads { downloadsGroup }
            }
            VStack(alignment: .leading, spacing: 26) { homeGroup; appGroup }
          }
        } else {
          VStack(alignment: .leading, spacing: 26) {
            watchingGroup
            deviceGroup
            if PlatformChrome.supportsDownloads { downloadsGroup }
            homeGroup
            appGroup
          }
        }
      }
      .padding(.horizontal, metrics.settingsInset ?? (sizeClass == .regular ? 32 : 16))
      .padding(.top, 8)
      .padding(.bottom, 32)
      .frame(maxWidth: metrics.settingsMaxWidth, alignment: .leading)
      .frame(maxWidth: .infinity)
    }
  }

  /// As a TV's own Settings: who is signed in on the left, one column of rows on the right.
  private func splitLayout(_ accountWidth: CGFloat) -> some View {
    HStack(alignment: .center, spacing: 60) {
      accountColumn
        .frame(width: accountWidth)
        .frame(maxHeight: .infinity)
        .focusGroup()
      VStack(alignment: .leading, spacing: 0) {
        // Fixed over the rows, always in sight: scrolled away with them, Up from the first group passed it for the
        // tab bar (which stays shown over this column), so the history could not be reached again.
        historyLink
          .padding(.horizontal, 24)
          .padding(.top, 30)
        ScrollView {
          VStack(alignment: .leading, spacing: 40) {
            watchingGroup
            deviceGroup
            homeGroup
            appGroup
          }
          // Room for the focused row, which grows past its edges; at the top as tall as the fade below, so a row
          // scrolled up to the edge stays clear of it.
          .padding(.horizontal, 24)
          .padding(.top, 64)
          .padding(.bottom, 30)
        }
        .scrollIndicators(.never)
        // The rows end under the history row, not behind it, and dissolve there: cut with a hard edge, half a line of
        // the TVmaze note hung under the history row as if broken.
        .clipped()
        .mask {
          VStack(spacing: 0) {
            // Clear for the first 32 pt, so a line half under the history row is gone, not dimmed.
            LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .clear, location: 0.5),
                                   .init(color: .black, location: 1)],
                           startPoint: .top, endPoint: .bottom)
              .frame(height: 64)
            Color.black
          }
        }
      }
      .focusGroup()
    }
    .padding(.horizontal, metrics.settingsInset ?? 0)
    .frame(maxWidth: metrics.settingsMaxWidth)
    .frame(maxWidth: .infinity)
  }

  /// A big avatar, the login, the subscription and the app's version; Retry in their place when the server fails.
  private var accountColumn: some View {
    VStack(spacing: 14) {
      Image(systemName: "person.fill")
        .font(.system(size: 110))
        .foregroundStyle(Color.KinoPub.text)
        .frame(width: 240, height: 240)
        .background(avatarFill, in: Circle())
        .padding(.bottom, 18)
        .accessibilityHidden(true)
      if model.loadFailed {
        Text("Profile_LoadFailed_HintShort")
          .font(.body)
          .foregroundStyle(Color.KinoPub.subtitle)
          .multilineTextAlignment(.center)
          .accessibilityIdentifier("profile.loadFailed")
        Button { model.fetch() } label: { Label("Error_Retry", systemImage: "arrow.clockwise") }
          .padding(.top, 16)
          .accessibilityIdentifier("profile.loadFailed.retry")
      } else {
        VStack(spacing: 10) {
          Text(model.userData.username)
            .font(.title2.weight(.bold))
            .foregroundStyle(Color.KinoPub.text)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
          Text(subscriptionText)
            .font(.body)
            .foregroundStyle(Color.KinoPub.subtitle)
            .multilineTextAlignment(.center)
        }
        .skeleton(enabled: model.userData.skeleton ?? false)
        .accessibilityElement(children: .combine)
      }
      version.padding(.top, 10)
    }
  }

  private var avatarFill: LinearGradient {
    LinearGradient(colors: [Color(red: 0.29, green: 0.29, blue: 0.31), Color(red: 0.165, green: 0.165, blue: 0.18)],
                   startPoint: .top, endPoint: .bottom)
  }

  private var version: some View {
    Text(verbatim: "KinoPub \(Bundle.main.appVersionLong)")
      .font(.footnote)
      .foregroundStyle(Color.KinoPub.subtitle)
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
        .background(avatarFill, in: Circle())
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
      historyLabel
        .padding(.horizontal, 16)
        .frame(minHeight: 52)
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .accessibilityIdentifier("profile.history")
  }

  /// The same row on a settings platter.
  private var historyLink: some View {
    NavigationLink(value: AppRoute.history) { historyLabel }
      .settingsRowButtonStyle()
      .accessibilityIdentifier("profile.history")
  }

  private var historyLabel: some View {
    HStack {
      Text("Profile_History_Button").foregroundStyle(Color.KinoPub.text)
      Spacer(minLength: 8)
      Image(systemName: "chevron.right")
        .font(.footnote.weight(.semibold))
        .foregroundStyle(Color.KinoPub.subtitle)
    }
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
    SettingsGroup("Profile_Section_Watching") { PlaybackSettingsRows() }
  }

  /// What the server sends to this device (read-only: it is changed in the account on the site).
  private var deviceGroup: some View {
    VStack(alignment: .leading, spacing: 8) {
      SettingsGroup("Profile_Section_Device") { DeviceSettingsRows(state: DeviceSync.shared.state) }
      Text("Profile_Device_Footer")
        .font(.footnote)
        .foregroundStyle(Color.KinoPub.subtitle)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.leading, metrics.settingsRowsShareCard ? 6 : 28)
    }
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("profile.device")
    .onAppear { DeviceSync.shared.refreshIfNeeded(service: appContext.deviceService) }
  }

  private var downloadsGroup: some View {
    SettingsGroup("Profile_Section_Downloads") { DownloadSettingsRows() }
  }

  private var homeGroup: some View {
    SettingsGroup("Profile_Section_Home") { HomeSettingsRows() }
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
        if metrics.offersLogExport {
          logsRow
          SettingsDivider()
        }
        // No skeleton: logging out must work even when the profile failed to load.
        Button {
          showLogoutAlert = true
        } label: {
          Text("Profile_Row_Logout")
            .foregroundStyle(Color.KinoPub.accentRed)
            .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
            .contentShape(Rectangle())
        }
        .settingsRowButtonStyle()
        .accessibilityIdentifier("profile.logout")
      }
      // Beside the rows it stands under the account.
      if metrics.settingsAccountWidth == nil { version.padding(.leading, 6) }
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
            .lineLimit(1)
            .fixedSize()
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
    .tint(Color.KinoPub.text)
    .confirmationDialog("Profile_Logs_ClearTitle", isPresented: $showClearLogs, titleVisibility: .visible) {
      Button("Profile_Logs_ClearConfirm", role: .destructive) {
        Journal.clear()
        logsSummary = LogExport.summary()
      }
      Button("Cancel", role: .cancel) {}
    } message: {
      Text("Profile_Logs_ClearMessage")
    }
    .systemDialogTint()
    .onAppear { logsSummary = LogExport.summary() }
    .onChange(of: logExport.file?.id) { logsSummary = LogExport.summary() }
  }

  /// "62 days left · until 15 February 2027" (whole days, rounded down). Counted on the dates' clock, so a fixture run
  /// (`-fixtureFixedDates YES`, the snapshots) shows the same «до …» every day.
  private var subscriptionText: String {
    let subscription = model.userData.subscription
    guard let period = SubscriptionPeriod(days: subscription.days, isActive: subscription.active,
                                          now: ScheduleClock.now) else {
      return String(localized: "Profile_SubscriptionInactive")
    }
    let until = String(localized: "Profile_SubscriptionUntil \(period.formattedEndDate(calendar: ScheduleClock.calendar))")
    guard period.daysLeft > 0 else { return until }
    return "\(String(localized: "Profile_SubscriptionDaysLeft \(period.daysLeft)")) · \(until)"
  }

  /// Name of the language the app runs in, in that language's own locale ("Русский", "English").
  private var currentLanguageName: String {
    let code = Bundle.main.preferredLocalizations.first ?? Locale.current.language.languageCode?.identifier ?? "en"
    let name = Locale(identifier: code).localizedString(forLanguageCode: code) ?? code
    return name.prefix(1).uppercased() + name.dropFirst()
  }
}

#Preview {
  ProfileView(model: ProfileModel(userService: UserServiceMock(),
                                  errorHandler: ErrorHandler(),
                                  authState: AuthState(authService: AuthorizationServiceMock(),
                                                       accessTokenService: AccessTokenServiceMock())))
}
