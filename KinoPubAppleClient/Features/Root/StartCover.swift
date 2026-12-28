//
//  StartCover.swift
//  KinoPubAppleClient
//

import SwiftUI
import KinoPubUI

/// Covers the start until Home's banner is there (`ChromeMetrics.coversStart`); never for long: a failed load, a
/// sign-in or another tab uncovers it too.
struct StartCover: ViewModifier {
  @Environment(NavigationState.self) private var navigationState
  private let isNeeded = PlatformChrome.platformDefault.metrics.coversStart

  func body(content: Content) -> some View {
    let isShown = isNeeded && navigationState.isStarting
    content
      .overlay {
        if isShown {
          SplashView()
            .allowsHitTesting(false)
            // The logo comes towards the viewer as Home appears behind it.
            .motionTransition(.opacity.combined(with: .scale(scale: 1.12)))
        }
      }
      .animation(.easeOut(duration: 0.5), value: isShown)
      .onChange(of: navigationState.selectedTab) { navigationState.isStarting = false }
      .task {
        guard isNeeded else { return }
        // Opened on another tab: no banner to wait for.
        if navigationState.selectedTab == .main { try? await Task.sleep(for: .seconds(5)) }
        navigationState.isStarting = false
      }
  }
}

/// The logo on the plain dark background, under it what the wait is for.
private struct SplashView: View {
  private let isTV = PlatformChrome.platformDefault.metrics.isFocusDriven
  @State private var isLit = false

  var body: some View {
    ZStack {
      PageBackground()
      VStack(spacing: isTV ? 44 : 32) {
        AppLogo(size: isTV ? 190 : 128)
        HStack(spacing: isTV ? 22 : 12) {
          ProgressView()
            .progressViewStyle(.circular)
          Text("Start_Loading")
            .font(.system(size: isTV ? 31 : 17, weight: .semibold))
            .foregroundStyle(.white.opacity(0.85))
        }
      }
      .scaleEffect(isLit ? 1 : 0.95)
      .opacity(isLit ? 1 : 0)
    }
    .tint(.white)
    .ignoresSafeArea()
    .accessibilityElement(children: .combine)
    .onAppear { withAnimation(.easeOut(duration: 0.6)) { isLit = true } }
  }
}

struct AppLogo: View {
  let size: CGFloat

  var body: some View {
    Image("kinopub_icon")
      .resizable()
      .scaledToFit()
      // Black with a white letter in the file: white with a black one, as on the Home Screen.
      .colorInvert()
      .frame(width: size, height: size)
      .shadow(color: .black.opacity(0.35), radius: 40, y: 16)
      .accessibilityHidden(true)
  }
}

/// Behind a page that has no art of its own (settings, sign-in, the library): the system's plain background.
struct PageBackground: View {
  var body: some View {
    Color.KinoPub.background
      .ignoresSafeArea()
      .allowsHitTesting(false)
      .accessibilityHidden(true)
  }
}
