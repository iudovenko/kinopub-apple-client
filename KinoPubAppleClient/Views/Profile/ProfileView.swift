//
//  SettingsView.swift
//  KinoPubAppleClient
//
//  Created by Kirill Kunst on 22.07.2023.
//
import SwiftUI
import KinoPubBackend
import KinoPubKit

struct ProfileView: View {
  
  @EnvironmentObject var navigationState: NavigationState
  @EnvironmentObject var errorHandler: ErrorHandler
  @Environment(\.appContext) var appContext
  @StateObject private var model: ProfileModel
  @State private var showLogoutAlert: Bool = false
    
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

          LabeledContent("Profile_Subscription", value: "\(model.userData.subscription.days) \("days".localized)")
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

        languageSection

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
      .background(Color.KinoPub.background)
      .navigationTitle("Profile")
      .task { await model.loadIfNeeded() }
      .refreshable { await model.reload() }
    }
  }

  /// The app language is a per-app system setting since iOS 16, so send the user there instead of restarting the app.
  private var languageSection: some View {
    Section {
#if os(iOS)
      Button {
        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
      } label: {
        Label("Language", systemImage: "globe")
      }
#endif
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
