//
//  SettingsView.swift
//  KinoPubAppleClient
//
//  Created by Kirill Kunst on 22.07.2023.
//
import SwiftUI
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
  
  var body: some View {
    @Bindable var errorHandler = errorHandler
    @Bindable var navigationState = navigationState
    NavigationStack(path: $navigationState.profileRoutes) {
      Form {
        Section {
          if model.loadFailed {
            // Inline, so the form does not jump and the card is not left as a skeleton forever.
            HStack {
              Label("Error_Server", systemImage: "wifi.exclamationmark")
                .foregroundStyle(Color.KinoPub.subtitle)
              Spacer()
              Button("Error_Retry") { model.fetch() }
                .buttonStyle(.bordered)
                .tint(Color.KinoPub.accent)
                .accessibilityIdentifier("profile.loadFailed.retry")
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("profile.loadFailed")
          } else {
          HStack(spacing: 16) {
            Image(systemName: "person.crop.circle.fill")
              .font(.largeTitle)
              .imageScale(.large)
              .foregroundStyle(Color.KinoPub.accent)
              .accessibilityHidden(true)
            Text(model.userData.username)
              .font(.title3.weight(.semibold))
          }
          .padding(.vertical, 4)
          .skeleton(enabled: model.userData.skeleton ?? false)

          LabeledContent("Profile_Subscription", value: subscriptionText)
            .skeleton(enabled: model.userData.skeleton ?? false)
          LabeledContent("Registration Date", value: "\(model.userData.registrationDateFormatted)")
            .skeleton(enabled: model.userData.skeleton ?? false)
          }
        }

        Section {
          NavigationLink(value: AppRoute.history) {
            Label("History_Title", systemImage: "clock.arrow.circlepath")
          }
        }

        streamQualitySection

        downloadQualitySection
        settingsSection

        Section {
          Button("Logout", role: .destructive) {
            showLogoutAlert = true
          }
          // No skeleton: logging out must work even when the profile failed to load.
          .confirmationDialog("Are you sure?", isPresented: $showLogoutAlert, titleVisibility: .visible) {
            Button("Logout", role: .destructive) { model.logout() }
            Button("Cancel", role: .cancel) { }
          }
#if os(macOS)
          .buttonStyle(PlainButtonStyle())
#endif
        } footer: {
          Text("\(String(localized: "App version")) \(Bundle.main.appVersionLong)")
        }
      }
      .scrollContentBackground(.hidden)
      // Readable width on iPad: a 640 pt column centered in the screen.
      .frame(maxWidth: 640)
      .frame(maxWidth: .infinity)
      .background(Color.KinoPub.background)
      .navigationTitle("Profile")
      .appRouteDestinations(appContext: appContext, errorHandler: errorHandler)
      .handleError(state: $errorHandler.state)
      .task { await model.loadIfNeeded() }
      .onAppear { hiddenCount = UserDefaultsContinueHiddenStore().marks().count + NewEpisodesHidden.store().marks().count }
      .refreshable { await model.reload() }
    }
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

  private var streamQualitySection: some View {
    Section {
      VStack(alignment: .leading, spacing: 10) {
        Label("Profile_StreamQuality", systemImage: "play.rectangle")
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
      }
      .padding(.vertical, 4)
    } footer: {
      Text("Profile_StreamQuality_Footer")
    }
  }

  private var downloadQualitySection: some View {
    Section {
      Picker(selection: $defaultQuality) {
        ForEach(DownloadQualityPreference.options, id: \.self) { height in
          Text(verbatim: DownloadQualityPreference.label(for: height)).tag(height)
        }
      } label: {
        Label("Profile_DefaultQuality", systemImage: "arrow.down.circle")
      }
    } footer: {
      Text("Profile_DefaultQuality_Footer")
    }
  }

  private var settingsSection: some View {
    Section {
      Toggle(isOn: wifiOnlyBinding) {
        Label("Profile_WiFiOnly", systemImage: "wifi")
      }
      .tint(Color.KinoPub.accent)
      Toggle(isOn: $autoplayNext) {
        Label("Profile_AutoplayNext", systemImage: "forward.end")
      }
      .tint(Color.KinoPub.accent)
      Toggle(isOn: $showTVTab) {
        Label("Profile_ShowTV", systemImage: "tv")
      }
      .tint(Color.KinoPub.accent)
      .accessibilityIdentifier("profile.showTV")
      Toggle(isOn: $showNewEpisodes) {
        Label("Profile_ShowNewEpisodes", systemImage: "sparkles.tv")
      }
      .tint(Color.KinoPub.accent)
      .accessibilityIdentifier("profile.showNewEpisodes")
      Toggle(isOn: $showWatchStatus) {
        Label {
          VStack(alignment: .leading, spacing: 2) {
            Text("Profile_ShowWatchStatus")
            Text("Profile_ShowWatchStatus_Footer")
              .font(.footnote)
              .foregroundStyle(Color.KinoPub.subtitle)
          }
        } icon: {
          Image(systemName: "checkmark.circle")
        }
      }
      .tint(Color.KinoPub.accent)
      .accessibilityIdentifier("profile.showWatchStatus")
#if os(iOS)
      // The app language is a per-app system setting since iOS 16: open Settings instead of restarting the app.
      Button {
        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
      } label: {
        LabeledContent {
          HStack(spacing: 6) {
            Text(verbatim: currentLanguageName)
            Image(systemName: "arrow.up.forward.app")
              .imageScale(.small)
              .accessibilityHidden(true)
          }
          .foregroundStyle(.secondary)
        } label: {
          // Title in the text colour like the other rows; the button tint stays on the icon only.
          Label {
            Text("Language").foregroundStyle(Color.KinoPub.text)
          } icon: {
            Image(systemName: "globe")
          }
        }
      }
#endif
      Button {
        UserDefaultsContinueHiddenStore().reset()
        NewEpisodesHidden.store().reset()
        hiddenCount = 0
        NotificationCenter.default.post(name: .continueHiddenChanged, object: nil)
      } label: {
        Label {
          Text("Continue_ResetHidden").foregroundStyle(Color.KinoPub.text)
        } icon: {
          Image(systemName: "eye")
        }
      }
      .disabled(hiddenCount == 0)
      .accessibilityIdentifier("profile.resetContinueHidden")
    } header: {
      Text("Profile_Settings")
    } footer: {
      Text("Continue_ResetHidden_Footer")
    }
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
