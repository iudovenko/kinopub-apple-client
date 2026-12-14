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
    NavigationStack {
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
          NavigationLink {
            HistoryView()
          } label: {
            Label("History_Title", systemImage: "clock.arrow.circlepath")
          }
        }

        settingsSection

        Section {
          Button("Logout", role: .destructive) {
            showLogoutAlert = true
          }
          .skeleton(enabled: model.userData.skeleton ?? false)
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

  private var settingsSection: some View {
    Section {
      Picker(selection: $defaultQuality) {
        ForEach(DownloadQualityPreference.options, id: \.self) { height in
          Text(verbatim: DownloadQualityPreference.label(for: height)).tag(height)
        }
      } label: {
        Label("Profile_DefaultQuality", systemImage: "arrow.down.circle")
      }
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
        Label("Language", systemImage: "globe")
      }
#endif
    } header: {
      Text("Profile_Settings")
    } footer: {
      Text("Profile_DefaultQuality_Footer")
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
