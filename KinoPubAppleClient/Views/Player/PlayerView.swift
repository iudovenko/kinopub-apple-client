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
  @EnvironmentObject var navigationState: NavigationState
  
  init(manager: @autoclosure @escaping () -> PlayerManager) {
    _playerManager = StateObject(wrappedValue: manager())
  }
  
  var body: some View {
    ZStack(alignment: .top) {
      // Only the video bleeds under the system bars; controls respect the safe area (notch, home indicator, rounded corners).
      videoPlayer
        .ignoresSafeArea()
      Group {
        backButton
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
    }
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
    NativePlayerView(manager: playerManager, onInteraction: { controlsInteraction() })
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
        // A glass circle keeps the glyph readable over bright video; shown and hidden with the other controls.
        Image(systemName: "chevron.backward")
          .font(.title3.weight(.semibold))
          .frame(width: 44, height: 44)
          .glassEffect(.regular.interactive(), in: .circle)
          .contentShape(Circle())
      })
      .accessibilityLabel("Player_Back")
      .buttonStyle(.plain)
      // Clear of AVKit's own top-left buttons (close / Picture in Picture), which it lays out from the same corner.
      .padding(.leading, 128)
      .padding(.top, 12)
      Spacer()
    }
    .fixedSize(horizontal: false, vertical: true)
  }
  
  /// Quality menu and autoplay switch. Audio / subtitle menus stay native.
  var topTrailingControls: some View {
    GlassEffectContainer(spacing: 12) {
      HStack(spacing: 12) {
        sleepTimerMenu
        qualityMenu
        autoplayButton
      }
    }
    .frame(maxWidth: .infinity, alignment: .trailing)
    .padding(.trailing, 16)
    .padding(.top, 12)
    .fixedSize(horizontal: false, vertical: true)
  }

  /// Sleep timer: fixed durations, "until the end of the episode / movie" and off.
  var sleepTimerMenu: some View {
    Menu {
      ForEach([15, 30, 60], id: \.self) { minutes in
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

#if os(iOS)
/// Native AVKit player: system transport controls, audio / subtitle menus, a playback speed menu and
/// Picture in Picture (also started automatically when the app goes to the background while playing).
private struct NativePlayerView: UIViewControllerRepresentable {

  @ObservedObject var manager: PlayerManager
  /// Any tap on the video (the native controls still get it too).
  var onInteraction: () -> Void

  func makeCoordinator() -> Coordinator {
    Coordinator(manager: manager)
  }

  func makeUIViewController(context: Context) -> AVPlayerViewController {
    let controller = AVPlayerViewController()
    controller.player = manager.player
    controller.delegate = context.coordinator
    controller.showsPlaybackControls = true
    controller.allowsPictureInPicturePlayback = true
    controller.canStartPictureInPictureAutomaticallyFromInline = true
    controller.updatesNowPlayingInfoCenter = true
    let speeds = PlaybackSpeedPreference.speeds.map { rate in
      AVPlaybackSpeed(rate: rate, localizedName: rate.formatted(.number.precision(.fractionLength(0...2))) + "×")
    }
    controller.speeds = speeds
    let saved = PlaybackSpeedPreference.load()
    if let speed = speeds.first(where: { $0.rate == saved }) {
      controller.selectSpeed(speed)
    }
    // Observes taps without taking them from AVKit, so our overlay can appear together with the native controls.
    let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleTap))
    tap.cancelsTouchesInView = false
    tap.delaysTouchesBegan = false
    tap.delaysTouchesEnded = false
    tap.delegate = context.coordinator
    controller.view.addGestureRecognizer(tap)
    // Double tap on the side thirds seeks 10 s; the middle stays with AVKit.
    let doubleTap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleDoubleTap(_:)))
    doubleTap.numberOfTapsRequired = 2
    doubleTap.delegate = context.coordinator
    controller.view.addGestureRecognizer(doubleTap)
    // Holding anywhere plays at 2x until released.
    let hold = UILongPressGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleHold(_:)))
    hold.minimumPressDuration = 0.4
    hold.delegate = context.coordinator
    controller.view.addGestureRecognizer(hold)
    // VoiceOver users cannot double tap the sides: offer the same seeks as custom actions.
    controller.view.accessibilityCustomActions = [
      UIAccessibilityCustomAction(name: String(localized: "Player_Seek10Back")) { [weak manager] _ in
        manager?.doubleTapSeek(zone: .back); return true
      },
      UIAccessibilityCustomAction(name: String(localized: "Player_Seek10Forward")) { [weak manager] _ in
        manager?.doubleTapSeek(zone: .forward); return true
      }
    ]
    context.coordinator.onInteraction = onInteraction
    return controller
  }

  func updateUIViewController(_ controller: AVPlayerViewController, context: Context) {
    // Reassigning the same player would reset the controls and an active Picture in Picture session.
    if controller.player !== manager.player {
      controller.player = manager.player
    }
    context.coordinator.onInteraction = onInteraction
  }

  final class Coordinator: NSObject, AVPlayerViewControllerDelegate, UIGestureRecognizerDelegate {
    private weak var manager: PlayerManager?
    var onInteraction: (() -> Void)?

    init(manager: PlayerManager) {
      self.manager = manager
    }

    // The player stays embedded in its screen, so there is nothing to dismiss or rebuild around Picture in Picture.
    func playerViewControllerShouldAutomaticallyDismissAtPictureInPictureStart(_ playerViewController: AVPlayerViewController) -> Bool {
      false
    }

    func playerViewController(_ playerViewController: AVPlayerViewController,
                              restoreUserInterfaceForPictureInPictureStopWithCompletionHandler completionHandler: @escaping (Bool) -> Void) {
      completionHandler(true)
    }

    func playerViewControllerWillStartPictureInPicture(_ playerViewController: AVPlayerViewController) {
      manager?.isPictureInPictureActive = true
    }

    func playerViewControllerDidStopPictureInPicture(_ playerViewController: AVPlayerViewController) {
      manager?.isPictureInPictureActive = false
    }

    @objc func handleTap() {
      onInteraction?()
    }

    @objc func handleDoubleTap(_ recognizer: UITapGestureRecognizer) {
      guard let view = recognizer.view else { return }
      let zone = PlayerGestureLayout.zone(x: recognizer.location(in: view).x, width: view.bounds.width)
      manager?.doubleTapSeek(zone: zone)
      onInteraction?()
    }

    @objc func handleHold(_ recognizer: UILongPressGestureRecognizer) {
      switch recognizer.state {
      case .began: manager?.beginSpeedBoost()
      case .ended, .cancelled, .failed: manager?.endSpeedBoost()
      default: break
      }
    }

    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
      guard let tap = gestureRecognizer as? UITapGestureRecognizer, tap.numberOfTapsRequired == 2,
            let view = gestureRecognizer.view else { return true }
      return PlayerGestureLayout.zone(x: tap.location(in: view).x, width: view.bounds.width) != .center
    }

    /// Other double taps (AVKit's zoom) wait for ours, so a side double tap seeks instead of zooming.
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                           shouldBeRequiredToFailBy otherGestureRecognizer: UIGestureRecognizer) -> Bool {
      (gestureRecognizer as? UITapGestureRecognizer)?.numberOfTapsRequired == 2
        && (otherGestureRecognizer as? UITapGestureRecognizer)?.numberOfTapsRequired == 2
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                           shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
      let ours = (gestureRecognizer as? UITapGestureRecognizer)?.numberOfTapsRequired == 2
      let theirs = (otherGestureRecognizer as? UITapGestureRecognizer)?.numberOfTapsRequired == 2
      return !(ours && theirs)
    }
  }
}
#endif
