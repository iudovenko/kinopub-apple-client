//
//  PlayerView.swift
//  KinoPubAppleClient
//
//  Created by Kirill Kunst on 3.08.2023.
//

import Foundation
import SwiftUI
import AVKit

struct PlayerView: View {
  
  @StateObject private var playerManager: PlayerManager
  @State private var hideNavigationBar = false
  @AppStorage(PlayerManager.autoplayDefaultsKey) private var autoplayNext = true
  @Environment(\.dismiss) private var dismiss
  @EnvironmentObject var navigationState: NavigationState
  
  init(manager: @autoclosure @escaping () -> PlayerManager) {
    _playerManager = StateObject(wrappedValue: manager())
  }
  
  var body: some View {
    ZStack(alignment: .top) {
      // Only the video bleeds under the system bars; controls respect the safe area (notch, home indicator, rounded corners).
      videoPlayer
        .ignoresSafeArea()
      backButton
      topTrailingControls
      statusOverlay
      if let continueTime = playerManager.continueTime {
        continueWatching(to: continueTime)
      }
    }
    .onReceive(NotificationCenter.default.publisher(for: .networkRestored)) { _ in
      if playerManager.playbackFailed { playerManager.retryPlayback() }
    }
#if os(macOS)
    .toolbar(.hidden, for: .windowToolbar)
    .onAppear(perform: {
      toggleSidebar()
    })
#endif
#if os(iOS)
    .navigationBarHidden(true)
    .toolbar(.hidden, for: .tabBar)
    .onChange(of: playerManager.isPlaying) { _, isPlaying in
      hideNavigationBar = isPlaying
    }
    .onAppear(perform: {
      UIApplication.shared.isIdleTimerDisabled = true
      AppDelegate.orientationLock = .landscape
      requestOrientation(.landscape)
      toggleSidebar()
      Task {
        await playerManager.fetchWatchMark()
      }
    })
    .onDisappear(perform: {
      UIApplication.shared.isIdleTimerDisabled = false
      AppDelegate.orientationLock = .all
      requestOrientation(.all)
    })
#endif
  }
  
#if os(iOS)
  /// Asks the window scene to rotate to (or release) the given orientations.
  private func requestOrientation(_ mask: UIInterfaceOrientationMask) {
    guard let scene = UIApplication.shared.connectedScenes.first(where: { $0.activationState == .foregroundActive }) as? UIWindowScene else { return }
    scene.requestGeometryUpdate(.iOS(interfaceOrientations: mask)) { _ in }
    scene.keyWindow?.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
  }
#endif

  var videoPlayer: some View {
    VideoPlayer(player: playerManager.player)
      .onAppear(perform: {
        playerManager.player.play()
      })
  }
  
  /// Spinner while buffering and a retry prompt if recovery failed.
  @ViewBuilder
  var statusOverlay: some View {
    if playerManager.playbackFailed {
      VStack(spacing: 14) {
        Image(systemName: "wifi.exclamationmark").font(.largeTitle)
        Text("Player_Error").font(.headline)
        Button("Player_Retry") { playerManager.retryPlayback() }
          .buttonStyle(.borderedProminent)
          .tint(Color.KinoPub.accent)
      }
      .padding(28)
      .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
      .frame(maxWidth: .infinity, maxHeight: .infinity)
    } else if playerManager.isBuffering {
      ProgressView()
        .controlSize(.large)
        .tint(.white)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .allowsHitTesting(false)
    }
  }

  var backButton: some View {
    HStack(alignment: .top) {
      Button(action: { dismiss() }, label: {
        // Fade only the glyph: a view with opacity 0 stops receiving taps, which made "back" unusable while playing.
        Image(systemName: "chevron.backward")
          .font(.title2)
          .opacity(hideNavigationBar ? 0.0 : 1.0)
      })
      .accessibilityLabel("Player_Back")
#if os(macOS)
      .buttonStyle(PlainButtonStyle())
#endif
      .frame(minWidth: 60, minHeight: 60)
      .padding(.leading, 8)
      .contentShape(Rectangle())
      Spacer()
    }
    .fixedSize(horizontal: false, vertical: true)
  }
  
  /// Quality menu and autoplay switch. Audio / subtitle menus stay native.
  var topTrailingControls: some View {
    GlassEffectContainer(spacing: 12) {
      HStack(spacing: 12) {
        qualityMenu
        autoplayButton
      }
    }
    .frame(maxWidth: .infinity, alignment: .trailing)
    .padding(.trailing, 16)
    .padding(.top, 12)
    .fixedSize(horizontal: false, vertical: true)
  }

  @ViewBuilder
  var qualityMenu: some View {
    if !playerManager.qualities.isEmpty {
      Menu {
        Button { playerManager.selectQuality(nil) } label: {
          qualityRow(Text("Quality_Auto"), selected: playerManager.selectedQuality == nil)
        }
        ForEach(playerManager.qualities, id: \.self) { quality in
          Button { playerManager.selectQuality(quality) } label: {
            qualityRow(Text(quality), selected: playerManager.selectedQuality == quality)
          }
        }
      } label: {
        Label(playerManager.selectedQuality ?? String(localized: "Quality_Auto"), systemImage: "slider.horizontal.3")
          .font(.subheadline.weight(.semibold))
          .padding(.horizontal, 12)
          .padding(.vertical, 8)
          .glassEffect(.regular.interactive(), in: .capsule)
          .opacity(hideNavigationBar ? 0.0 : 1.0)
      }
    }
  }

  @ViewBuilder
  private func qualityRow(_ title: Text, selected: Bool) -> some View {
    if selected {
      Label { title } icon: { Image(systemName: "checkmark") }
    } else {
      title
    }
  }

  @ViewBuilder
  var autoplayButton: some View {
    if playerManager.hasNextEpisode {
      Group {
        Button { autoplayNext.toggle() } label: {
          Label(autoplayNext ? "Autoplay_On" : "Autoplay_Off",
                systemImage: autoplayNext ? "forward.end.circle.fill" : "forward.end.circle")
            .font(.subheadline.weight(.semibold))
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .glassEffect(.regular.interactive(), in: .capsule)
            .opacity(hideNavigationBar ? 0.0 : 1.0)
        }
        .tint(autoplayNext ? Color.KinoPub.accent : .white)
      }
    }
  }

  func continueWatching(to continueTime: TimeInterval) -> some View {
    VStack(alignment: .center) {
      Spacer()
      PlayerContinueWatchingView(time: continueTime, onContinueWatching: {
        playerManager.seekToContinueWatching()
      }, onCancelContinueWatching: {
        playerManager.cancelContinueWatching()
      })
      .frame(minWidth: 180)
      .fixedSize()
      .padding(.bottom, 24)
    }
    
  }
  
  private func toggleSidebar() {
    navigationState.columnVisibility = .detailOnly
  }
}
