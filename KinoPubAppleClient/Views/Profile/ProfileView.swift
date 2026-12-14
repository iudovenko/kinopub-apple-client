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
  
  @EnvironmentObject var navigationState: NavigationState
  @EnvironmentObject var errorHandler: ErrorHandler
  @Environment(\.appContext) var appContext
  @StateObject private var model: ProfileModel
  @State private var showLogoutAlert: Bool = false
  @AppStorage(DownloadQualityPreference.defaultsKey) private var defaultQuality = DownloadQualityPreference.fallbackHeight
  @AppStorage(PlayerManager.autoplayDefaultsKey) private var autoplayNext = true
  @AppStorage(DownloadManager<DownloadMeta>.wifiOnlyDefaultsKey) private var wifiOnly = false
    
  init(model: @autoclosure @escaping () -> ProfileModel) {
    _model = StateObject(wrappedValue: model())
  }
  
  var body: some View {
    NavigationStack(path: $navigationState.profileRoutes) {
      Form {
        if model.loadFailed {
          Section {
            ContentUnavailableView {
              Label("Error_Server", systemImage: "wifi.exclamationmark")
            } actions: {
              Button("Error_Retry") { model.fetch() }
                .buttonStyle(.borderedProminent)
                .tint(Color.KinoPub.accent)
            }
            .listRowBackground(Color.clear)
          }
        }
        Section {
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

        Section {
          NavigationLink(value: ProfileRoutes.history) {
            Label("History_Title", systemImage: "clock.arrow.circlepath")
          }
        }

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
      .navigationDestination(for: ProfileRoutes.self) { route in
        switch route {
        case .history:
          HistoryView()
        case .details(let item):
          RouteDestinations.mediaItem(id: item.id, linkProvider: ProfileRoutesLinkProvider(),
                                      appContext: appContext, errorHandler: errorHandler)
        case .detailsById(let id):
          RouteDestinations.mediaItem(id: id, linkProvider: ProfileRoutesLinkProvider(),
                                      appContext: appContext, errorHandler: errorHandler)
        case .player(let item):
          RouteDestinations.pushedPlayer(item, watchMode: .media, appContext: appContext)
        case .trailerPlayer(let item):
          RouteDestinations.pushedPlayer(item, watchMode: .trailer, appContext: appContext)
        }
      }
      .handleError(state: $errorHandler.state)
      .task { await model.loadIfNeeded() }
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
    } header: {
      Text("Profile_Settings")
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
