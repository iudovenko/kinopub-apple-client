//
//  PlayerView.swift
//  KinoPubAppleClient
//
//  Created by Kirill Kunst on 3.08.2023.
//

import Foundation
import SwiftUI
import KinoPubPlayer
import AVKit
import KinoPubUI

struct PlayerView: View {
  
  @StateObject private var playerManager: PlayerManager
  /// Our top controls (back, quality, autoplay) follow the native ones: shown on a tap and while paused, hidden
  /// a few seconds into playback.
  @State private var controlsVisible = true
  /// Bumped on every interaction: restarts the auto-hide countdown.
  @State private var controlsActivity = 0
  @AppStorage(PlayerManager.autoplayDefaultsKey) private var autoplayNext = true
  @Environment(\.dismiss) private var dismiss
  @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled
  @Environment(NavigationState.self) var navigationState: NavigationState
  /// The «Episodes» panel is open (the video is paused under it).
  @State private var showsEpisodes = false
  /// Playing when the panel opened: closing it without a pick resumes.
  @State private var wasPlayingBeforeEpisodes = false
  
  init(manager: @autoclosure @escaping () -> PlayerManager) {
    _playerManager = StateObject(wrappedValue: manager())
  }
  
  var body: some View {
    ZStack(alignment: .top) {
      // Only the video bleeds under the system bars; controls respect the safe area (notch, home indicator, rounded corners).
      videoPlayer
        .ignoresSafeArea()
      Group {
        // No own back button: AVKit's native close button (top left) already closes the player.
        topTrailingControls
      }
      // Using our controls counts as activity too (taps on them do not reach the video view).
      .simultaneousGesture(TapGesture().onEnded { controlsInteraction() })
      // Hidden controls must not take touches meant for the native controls underneath.
      .opacity(hidesControls ? 0 : 1)
      .allowsHitTesting(!hidesControls)
      .accessibilityHidden(hidesControls)
      .animation(.easeInOut(duration: 0.25), value: hidesControls)
      statusOverlay
      bottomOverlays
      gestureHUDOverlay
      episodesPanelOverlay
    }
    .animation(.spring(duration: 0.35), value: showsEpisodes)
    .animation(.spring(duration: 0.35), value: playerManager.resumedFrom)
    .animation(.spring(duration: 0.35), value: playerManager.introSkipOffered)
    .animation(.spring(duration: 0.35), value: playerManager.nextEpisodeOffer == nil)
    .animation(.spring(duration: 0.35), value: showsEndCard)
    .animation(.easeInOut(duration: 0.2), value: playerManager.gestureHUD)
    .onReceive(NotificationCenter.default.publisher(for: .networkRestored)) { _ in
      playerManager.handleNetworkRestored()
    }
    .onChange(of: playerManager.isPlaying) { _, isPlaying in
#if os(iOS)
      // Paused or ended playback lets the screen lock as usual.
      UIApplication.shared.isIdleTimerDisabled = isPlaying
#endif
      if isPlaying {
        controlsActivity += 1
      } else {
        controlsVisible = true
      }
    }
    .task(id: controlsActivity) {
      // About the native controls' own delay; paused playback keeps everything visible.
      try? await Task.sleep(for: .seconds(4))
      guard !Task.isCancelled, playerManager.isPlaying else { return }
      controlsVisible = false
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
    .onAppear(perform: {
      UIApplication.shared.isIdleTimerDisabled = playerManager.isPlaying
      // iPad (and Mac) windows rotate freely and may be split: forcing landscape only makes sense on a phone.
      if isPhone {
        AppDelegate.orientationLock = .landscape
        requestOrientation(.landscape)
      }
    })
    .onDisappear(perform: {
      // Closing clears `player` before the cover goes away: then stop for good. Anything else covering the
      // player only pauses, and `start()` resumes on the way back.
      if navigationState.player == nil {
        playerManager.stop()
      } else {
        playerManager.pause()
      }
      UIApplication.shared.isIdleTimerDisabled = false
      if isPhone {
        AppDelegate.orientationLock = .all
        requestOrientation(.all)
      }
    })
#endif
  }

  /// VoiceOver users keep the controls: they cannot see them come back on a tap.
  private var hidesControls: Bool {
    !controlsVisible && !voiceOverEnabled
  }

  /// Any touch on the video: show our controls together with the native ones and restart the countdown.
  private func controlsInteraction() {
    controlsVisible = true
    controlsActivity += 1
  }

#if os(iOS)
  private var isPhone: Bool { UIDevice.current.userInterfaceIdiom == .phone }

  /// Asks the window scene to rotate to (or release) the given orientations.
  private func requestOrientation(_ mask: UIInterfaceOrientationMask) {
    guard let scene = UIApplication.shared.connectedScenes.first(where: { $0.activationState == .foregroundActive }) as? UIWindowScene else { return }
    scene.requestGeometryUpdate(.iOS(interfaceOrientations: mask)) { _ in }
    // The player is a full screen cover: the presented controllers decide too, not only the root.
    var controller = scene.keyWindow?.rootViewController
    while let current = controller {
      current.setNeedsUpdateOfSupportedInterfaceOrientations()
      controller = current.presentedViewController
    }
  }
#endif

  var videoPlayer: some View {
#if os(iOS)
    // AVPlayerViewController (not SwiftUI's VideoPlayer) for native controls plus speed menu and Picture in Picture.
    NativePlayerView(manager: playerManager, onInteraction: { controlsInteraction() }, onSwipeDown: { dismiss() })
      .accessibilityIdentifier("player.container")
      .onAppear(perform: {
        playerManager.start()
      })
#else
    VideoPlayer(player: playerManager.player)
      .onAppear(perform: {
        playerManager.start()
      })
#endif
  }
  
  /// Spinner while buffering and a retry prompt if recovery failed.
  @ViewBuilder
  var statusOverlay: some View {
    if playerManager.playbackFailed {
      VStack(spacing: 14) {
        Image(systemName: "wifi.exclamationmark").font(.largeTitle)
        Text("Player_Error").font(.headline)
        Button { playerManager.retryPlayback() } label: { Text("Player_Retry").foregroundStyle(Color.black) }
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

  /// Autoplay switch, sleep timer and quality menu. Audio / subtitle menus stay native.
  var topTrailingControls: some View {
    GlassEffectContainer(spacing: 12) {
      HStack(spacing: 12) {
        episodesButton
        // Autoplay sits leftmost: on the right it ran into AVKit's own buttons.
        autoplayButton
        sleepTimerMenu
        qualityMenu
      }
    }
    .frame(maxWidth: .infinity, alignment: .trailing)
    .padding(.trailing, 16)
    .padding(.top, 12)
    .fixedSize(horizontal: false, vertical: true)
  }

  /// «Episodes»: series only; opens the panel at the right edge and pauses the video under it.
  @ViewBuilder
  var episodesButton: some View {
    if playerManager.showId != nil {
      Button { openEpisodes() } label: {
        Label("Player_Episodes", systemImage: "list.bullet")
          .font(.subheadline.weight(.semibold))
          .padding(.horizontal, 12)
          .padding(.vertical, 8)
          .frame(minHeight: 44)
          .glassEffect(.regular.interactive(), in: .capsule)
      }
      .buttonStyle(.plain)
      .foregroundStyle(.white)
      .accessibilityIdentifier("player.episodes.open")
    }
  }

  private func openEpisodes() {
    wasPlayingBeforeEpisodes = playerManager.isPlaying
    playerManager.player.pause()
    showsEpisodes = true
  }

  private func closeEpisodes(resume: Bool) {
    showsEpisodes = false
    if resume, wasPlayingBeforeEpisodes { playerManager.player.play() }
    controlsInteraction()
  }

  /// The panel plus a tap-catcher over the video that closes it.
  @ViewBuilder
  var episodesPanelOverlay: some View {
    if showsEpisodes {
      GeometryReader { proxy in
        HStack(spacing: 0) {
          Color.black.opacity(0.25)
            .contentShape(Rectangle())
            .onTapGesture { closeEpisodes(resume: true) }
            .accessibilityHidden(true)
          PlayerEpisodesPanel(manager: playerManager,
                              onClose: { closeEpisodes(resume: false) },
                              onOpenShow: { openShowPage() })
            .frame(width: min(380, proxy.size.width * 0.9))
            .gesture(DragGesture(minimumDistance: 30).onEnded { value in
              if value.translation.width > 80 { closeEpisodes(resume: true) }
            })
        }
      }
      .ignoresSafeArea(edges: [.top, .bottom])
      .transition(.move(edge: .trailing).combined(with: .opacity))
    }
  }

  /// Closes the player (the position is stored on the way out) and opens the show at its episodes.
  private func openShowPage() {
    guard let show = playerManager.showId else { return }
    showsEpisodes = false
    navigationState.player = nil
    navigationState.push(.episodes(show))
  }

  /// Sleep timer: fixed durations, "until the end of the episode / movie" and off.
  var sleepTimerMenu: some View {
    Menu {
      ForEach([10, 15, 20, 30, 60], id: \.self) { minutes in
        Button { playerManager.setSleepTimer(.minutes(minutes)) } label: {
          Text("Player_SleepTimer_Minutes \(minutes)")
        }
      }
      Button { playerManager.setSleepTimer(.endOfItem) } label: {
        Text(playerManager.isPlayingEpisode ? "Player_SleepTimer_EndEpisode" : "Player_SleepTimer_EndMovie")
      }
      if playerManager.sleepTimer.isActive {
        Button(role: .destructive) { playerManager.setSleepTimer(nil) } label: {
          Text("Player_SleepTimer_Off")
        }
      }
    } label: {
      HStack(spacing: 6) {
        Image(systemName: playerManager.sleepTimer.isActive ? "moon.zzz.fill" : "moon.zzz")
        if let deadline = playerManager.sleepTimer.deadline {
          TimelineView(.periodic(from: .now, by: 1)) { context in
            Text(Self.clock(max(deadline.timeIntervalSince(context.date), 0)))
              .monospacedDigit()
          }
        }
      }
      .font(.subheadline.weight(.semibold))
      .padding(.horizontal, 12)
      .padding(.vertical, 8)
      .glassEffect(.regular.interactive(), in: .capsule)
    }
    .accessibilityIdentifier("player.sleepTimer")
    .accessibilityLabel(Text("Player_SleepTimer"))
  }

  private static func clock(_ seconds: TimeInterval) -> String {
    let total = Int(seconds.rounded(.up))
    return String(format: "%d:%02d", total / 60, total % 60)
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
      }
      .accessibilityIdentifier("player.quality")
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
        }
        .tint(autoplayNext ? Color.KinoPub.accent : .white)
        .accessibilityIdentifier("player.autoplay")
      }
    }
  }

  /// The item ended with nothing to continue with (the "next episode" card, if any, takes precedence).
  private var showsEndCard: Bool {
    playerManager.playbackEnded && playerManager.nextEpisodeOffer == nil && !playerManager.isPictureInPictureActive
  }

  /// "Start over" capsule, "next episode" card and end card, above the native transport bar. Only they take touches.
  var bottomOverlays: some View {
    VStack(alignment: .trailing, spacing: 12) {
      Spacer(minLength: 0)
      if showsEndCard {
        PlayerEndCard(isEpisode: playerManager.isPlayingEpisode,
                      onNextEpisode: playerManager.hasNextEpisode ? { playerManager.playNextEpisodeFromEndCard() } : nil,
                      onReplay: { playerManager.replay() },
                      onClose: { dismiss() })
          .transition(.move(edge: .trailing).combined(with: .opacity))
      } else if let offer = playerManager.nextEpisodeOffer {
        PlayerNextEpisodeCard(offer: offer,
                              onWatchNow: { playerManager.watchNextEpisodeNow() },
                              onCancel: { playerManager.dismissNextEpisodeOffer() })
          .transition(.move(edge: .trailing).combined(with: .opacity))
      } else if playerManager.introSkipOffered {
        Button { playerManager.skipIntro() } label: {
          Label("Player_SkipIntro", systemImage: "forward.fill")
            .font(.subheadline.weight(.semibold))
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .foregroundStyle(.white)
        .glassEffect(.regular.interactive(), in: .capsule)
        .accessibilityIdentifier("player.skipIntro")
        .transition(.move(edge: .bottom).combined(with: .opacity))
      } else if let resumedFrom = playerManager.resumedFrom {
        PlayerStartOverCapsule(resumedFrom: resumedFrom) {
          playerManager.startOver()
        }
        .transition(.move(edge: .bottom).combined(with: .opacity))
        // Hidden again after a while; VoiceOver users get more time to reach it.
        .task(id: resumedFrom) {
          try? await Task.sleep(for: .seconds(voiceOverEnabled ? 20 : 6))
          guard !Task.isCancelled, playerManager.resumedFrom == resumedFrom else { return }
          playerManager.dismissStartOver()
        }
      }
    }
    .frame(maxWidth: .infinity, alignment: .trailing)
    .padding(.trailing, 24)
    .padding(.bottom, 110)
  }

  /// Feedback of the double tap / long press gestures; never takes touches and fades after a moment.
  @ViewBuilder
  var gestureHUDOverlay: some View {
    if let hud = playerManager.gestureHUD {
      let isBack: Bool = { if case .seek(let seconds) = hud { return seconds < 0 } else { return false } }()
      HStack {
        if !isBack { Spacer() }
        Group {
          switch hud {
          case .seek(let seconds):
            Label("Player_SeekBack \(abs(seconds))", systemImage: seconds < 0 ? "gobackward" : "goforward")
          case .speedBoost:
            Label("2×", systemImage: "forward.fill")
          }
        }
        .font(.title3.weight(.semibold))
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .glassEffect(.regular, in: .capsule)
        .accessibilityIdentifier("player.hud")
        if isBack || hud == .speedBoost { Spacer() }
      }
      .padding(.horizontal, 60)
      .frame(maxHeight: .infinity)
      .allowsHitTesting(false)
      .transition(.opacity)
      .task(id: hud) {
        guard hud != .speedBoost else { return }
        try? await Task.sleep(for: .milliseconds(700))
        if playerManager.gestureHUD == hud { playerManager.gestureHUD = nil }
      }
    }
  }

#if os(macOS)
  private func toggleSidebar() {
    navigationState.columnVisibility = .detailOnly
  }
#endif
}
