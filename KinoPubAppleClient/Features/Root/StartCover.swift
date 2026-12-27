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

/// The logo (over soft colours on a TV), under it what the wait is for.
private struct SplashView: View {
  private let isTV = PlatformChrome.platformDefault.metrics.isFocusDriven
  @State private var isLit = false
  @Environment(\.chromeMetrics) private var metrics

  var body: some View {
    ZStack {
      if metrics.showsArtHeaders { PageBackground() } else { SplashColors() }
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

/// Blue, violet and teal flowing into each other, slowly.
private struct SplashColors: View {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var hasDrifted = false

  var body: some View {
    MeshGradient(width: 3, height: 3,
                 points: [[0, 0], [hasDrifted ? 0.65 : 0.4, 0], [1, 0],
                          [0, hasDrifted ? 0.6 : 0.4], [hasDrifted ? 0.4 : 0.6, hasDrifted ? 0.4 : 0.6], [1, 0.5],
                          [0, 1], [0.5, 1], [1, 1]],
                 colors: [Color(red: 0.07, green: 0.10, blue: 0.24), Color(red: 0.10, green: 0.20, blue: 0.38),
                          Color(red: 0.05, green: 0.22, blue: 0.30),
                          Color(red: 0.20, green: 0.11, blue: 0.34), Color(red: 0.16, green: 0.22, blue: 0.44),
                          Color(red: 0.06, green: 0.26, blue: 0.34),
                          Color(red: 0.09, green: 0.05, blue: 0.17), Color(red: 0.17, green: 0.09, blue: 0.28),
                          Color(red: 0.05, green: 0.09, blue: 0.20)])
      .onAppear {
        guard !reduceMotion else { return }
        withAnimation(.easeInOut(duration: 5).repeatForever(autoreverses: true)) { hasDrifted = true }
      }
  }
}
