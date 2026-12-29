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
import KinoPubLogging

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
  @Environment(\.verticalSizeClass) private var verticalSizeClass
  /// The player's width and the status bar's height: where the video goes while the episodes sheet is open.
  @State private var screenWidth: CGFloat = 0
  @State private var topInset: CGFloat = 0
  /// Phone: the rotate button forced this orientation; physical rotation takes over again once the phone is held
  /// that way (or turned back), as in YouTube.
#if os(iOS)
  @State private var forcedOrientation: UIInterfaceOrientationMask?
#endif
  @Environment(\.chromeMetrics) private var metrics
  
  init(manager: @autoclosure @escaping () -> PlayerManager) {
    _playerManager = StateObject(wrappedValue: manager())
  }
  
  var body: some View {
    ZStack(alignment: .top) {
      // Only the video bleeds under the system bars; controls respect the safe area (notch, home indicator, rounded corners).
      // Upright with the episodes sheet open, the video moves to the top edge so the sheet never covers it.
      videoPlayer
        .frame(height: phoneSheetOpen ? EpisodesSheetLayout.videoHeight(width: screenWidth) : nil)
        .padding(.top, phoneSheetOpen ? topInset : 0)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .ignoresSafeArea()
      if metrics.showsPlayerOverlays {
      Group {
        // No own back button: AVKit's native close button (top left) already closes the player.
        playerControls
      }
      // Using our controls counts as activity too (taps on them do not reach the video view).
      .simultaneousGesture(TapGesture().onEnded { controlsInteraction() })
      // Hidden controls must not take touches meant for the native controls underneath.
      // A phone's episodes list covers the corner of the controls: they step aside while it is open.
      .opacity(hidesControls || phoneEpisodesOpen ? 0 : 1)
      .allowsHitTesting(!hidesControls && !phoneEpisodesOpen)
      .accessibilityHidden(hidesControls || phoneEpisodesOpen)
      .animation(.easeInOut(duration: 0.25), value: hidesControls)
      }
      statusOverlay
      if metrics.showsPlayerOverlays {
        // A TV has none of these: the transport bar and its prompts cover them (docs/specs/tvos.md §1.5).
        bottomOverlays
        gestureHUDOverlay
        episodesPanelOverlay
      }
    }
    // «Начать сначала?» goes away after a while, shown or not (a TV offers it in the transport bar); VoiceOver
    // users get more time to reach it.
    .task(id: playerManager.resumedFrom) {
      guard let resumedFrom = playerManager.resumedFrom else { return }
      try? await Task.sleep(for: .seconds(voiceOverEnabled ? 20 : 6))
      guard !Task.isCancelled, playerManager.resumedFrom == resumedFrom else { return }
      playerManager.dismissStartOver()
    }
    .onGeometryChange(for: CGSize.self) { CGSize(width: $0.size.width, height: $0.safeAreaInsets.top) } action: {
      screenWidth = $0.width
      topInset = $0.height
    }
    .animation(.spring(duration: 0.35), value: showsEpisodes)
    .animation(.spring(duration: 0.35), value: playerManager.resumedFrom)
    .animation(.spring(duration: 0.35), value: playerManager.resumeOffer)
    .overlay(alignment: .topLeading) { ResumeOfferMarker(offer: playerManager.resumeOffer) }
    .overlay(alignment: .topTrailing) { PlayingEpisodeMarker(position: playerManager.currentEpisodePosition, ended: playerManager.playbackEnded) }
    .overlay(alignment: .bottomLeading) { NextEpisodeOfferMarker(offer: playerManager.playbackEnded ? nil : playerManager.nextEpisodeOffer) }
    .onChange(of: voiceOverEnabled, initial: true) {
      playerManager.resumeOfferWindow = voiceOverEnabled ? ResumeOfferPolicy.voiceOverWindow : ResumeOfferPolicy.window
    }
    .animation(.spring(duration: 0.35), value: playerManager.nextEpisodeOffer == nil)
    .animation(.spring(duration: 0.35), value: showsEndCard)
    .animation(.easeInOut(duration: 0.2), value: playerManager.gestureHUD)
    .onReceive(NotificationCenter.default.publisher(for: .networkRestored)) { _ in
      playerManager.handleNetworkRestored()
    }
    .onReceive(NotificationCenter.default.publisher(for: .networkLost)) { _ in
      playerManager.handleNetworkLost()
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
#if os(iOS)
    .onReceive(NotificationCenter.default.publisher(for: UIDevice.orientationDidChangeNotification)) { _ in
      releaseForcedOrientationIfHeld()
    }
#endif
    .task(id: controlsActivity) {
      // About the native controls' own delay; paused playback keeps everything visible.
      try? await Task.sleep(for: .seconds(4))
      guard !Task.isCancelled, playerManager.isPlaying else { return }
      controlsVisible = false
    }
    .playerWindowChrome(manager: playerManager)
#if os(iOS)
    .toolbarVisibility(.hidden, for: .navigationBar)
    .toolbarVisibility(.hidden, for: .tabBar)
    .onAppear(perform: {
      UIApplication.shared.isIdleTimerDisabled = playerManager.isPlaying
      // Phone: the rest of the app is portrait only; the player opens as the phone is held and then rotates
      // freely (episodes come as a sheet in portrait). iPad (and Mac) windows always rotate freely.
      if isPhone {
        AppDelegate.orientationLock = .allButUpsideDown
        requestOrientation(.allButUpsideDown)
      }
    })
    .onDisappear(perform: {
      UIApplication.shared.isIdleTimerDisabled = false
      if isPhone {
        AppDelegate.orientationLock = AppDelegate.screensOrientations
        requestOrientation(AppDelegate.screensOrientations)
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
  /// A phone screen (an iPhone, a foldable folded): portrait lock, the rotate button, the episodes sheet. An
  /// unfolded foldable takes the iPad path.
  private var isPhone: Bool { AppDelegate.isPhoneScreen() }
#else
  private var isPhone: Bool { false }
#endif

#if os(iOS)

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
    PlayerVideoSurface(manager: playerManager, onInteraction: { controlsInteraction() }, onSwipeDown: { dismiss() },
                       onOpenShow: { openShowPage() })
      .accessibilityIdentifier("player.container")
      .onAppear(perform: {
        playerManager.start()
      })
  }
  
  /// Spinner while buffering and a retry prompt if recovery failed.
  @ViewBuilder
  var statusOverlay: some View {
    if playerManager.playbackFailed {
      VStack(spacing: 14) {
        Image(systemName: "wifi.exclamationmark").font(.largeTitle)
        Text("Player_Error").font(.headline)
        // White, as every primary action: green is only for progress, ✓ and toggles.
        Button { playerManager.retryPlayback() } label: {
          Label("Player_Retry", systemImage: "arrow.clockwise").font(.headline).foregroundStyle(Color.black)
        }
        .buttonStyle(.glassProminent)
        .tint(Color.white)
        .controlSize(.large)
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

  /// The top band belongs to the system (volume HUD, AVKit's close / PiP / AirPlay and volume buttons): our controls
  /// sit at the bottom. iPad / Mac: «⏮ ⏭ Следующая серия» above AVKit's title on the left, «Серии», a running sleep
  /// timer and the settings above its audio / subtitles button on the right. Phone: one glass capsule of icons
  /// [⏭ ☰ ⚙ ⤢] on the right, like AVKit's own PiP / AirPlay capsule; narrow enough to stay clear of its ⟲ ▶ ⟳.
  var playerControls: some View {
    GlassEffectContainer(spacing: 12) {
      HStack(alignment: .bottom, spacing: 12) {
        if !isPhone {
          HStack(spacing: 12) {
            previousEpisodeButton
            nextEpisodeButton
          }
        }
        Spacer(minLength: 12)
        HStack(spacing: 8) {
          sleepTimerBadge
          HStack(spacing: isPhone ? 10 : 12) {
            if isPhone { nextEpisodeButton }
            episodesButton
            settingsMenu
#if os(iOS)
            rotateButton
#endif
          }
          .glassEffect(clusterGlass, in: .capsule)
        }
      }
      .frame(maxHeight: .infinity, alignment: .bottom)
      .padding(.leading, edgeLeading)
      .padding(.trailing, edgeTrailing)
      .padding(.bottom, controlsBottom)
    }
  }

  /// Each button's own glass (iPad, Mac); on a phone the buttons are segments of one capsule.
  /// Clear glass, as AVKit's own small controls (its player dims the video under them).
  private var buttonGlass: Glass { isPhone ? .identity : .clear.interactive() }
  private var clusterGlass: Glass { isPhone ? .clear.interactive() : .identity }
  /// AVKit's glyph size and weight (its audio / subtitles icons).
  static let glyph = Font.system(size: 20, weight: .medium)
  /// On AVKit's lines: its title and scrubber (20 pt from the edge upright and on iPad), its audio / subtitles
  /// capsule (iPad 12 pt; on a phone on its side its scrubber's right end).
  private var edgeLeading: CGFloat { isPhone && !isPhonePortrait ? 0 : 20 }
  /// A phone on its side: AVKit's bar keeps 38 pt from the screen edge, inside the 62 pt safe area, hence −24.
  private var edgeTrailing: CGFloat { isPhonePortrait ? 20 : isPhone ? -24 : 12 }
  /// Above AVKit's bottom block (title with its subtitle, the audio / subtitles capsule, the scrubber), from the
  /// safe area. Measured on an iPhone 18 Pro and an iPad; see testPlayerNextEpisodeAndControlsClearOfSystemControls.
  private var controlsBottom: CGFloat { isPhonePortrait ? 140 : isPhone ? 101 : 122 }
  /// The row's height plus the gap to the cards above it.
  private static let controlsRowRoom: CGFloat = 56

  /// «Предыдущая серия»: icon only, shown only when there is one (it is the rarer action).
  @ViewBuilder
  var previousEpisodeButton: some View {
    if !isPhone, playerManager.showId != nil, let previous = playerManager.previousEpisode {
      Button { playerManager.skipToPreviousEpisode() } label: {
        Image(systemName: "backward.end")
          .font(Self.glyph)
          .frame(width: 44, height: 44)
          .contentShape(Circle())
          .glassEffect(.clear.interactive(), in: .circle)
      }
      .buttonStyle(.plain)
      .foregroundStyle(.white)
      .accessibilityLabel(Text("Player_PreviousEpisode"))
      .accessibilityValue(Text(verbatim: "S\(previous.seasonNumber ?? 1)E\(previous.number)"))
      .accessibilityIdentifier("player.previous")
      .help(Text("Player_PreviousEpisode"))
    }
  }

  /// «Следующая серия»: series only, like «Серии». Without one (last episode, offline without the next one
  /// downloaded) it is disabled on iPad / Mac and left out of the phone's capsule; gone while the countdown or end
  /// card already offers it.
  @ViewBuilder
  var nextEpisodeButton: some View {
    if playerManager.showId != nil, playerManager.nextEpisodeOffer == nil, !showsEndCard,
       !isPhone || playerManager.hasNextEpisode {
      Button { playerManager.skipToNextEpisode() } label: {
        if isPhone {
          Image(systemName: "forward.end")
            .font(Self.glyph)
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
        } else {
          Label { Text("Player_NextEpisode") } icon: { Image(systemName: "forward.end").font(Self.glyph) }
            .font(.body.weight(.semibold))
            .padding(.horizontal, 16)
            
            .frame(minHeight: 44)
            .glassEffect(.clear.interactive(), in: .capsule)
        }
      }
      .buttonStyle(.plain)
      .foregroundStyle(.white)
      .disabled(!playerManager.hasNextEpisode)
      .opacity(playerManager.hasNextEpisode ? 1 : 0.4)
      .accessibilityLabel(Text("Player_NextEpisode"))
      .accessibilityIdentifier("player.next")
      .help(Text("Player_NextEpisode"))
    }
  }

  /// «Episodes»: series only; opens the panel at the right edge and pauses the video under it.
  @ViewBuilder
  var episodesButton: some View {
    if playerManager.showId != nil {
      Button { openEpisodes() } label: {
        if isPhone {
          // Phone: a segment of the capsule, so the row stays clear of AVKit's ⟲ ▶ ⟳.
          Image(systemName: "list.bullet")
            .font(Self.glyph)
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
        } else {
          Label { Text("Player_Episodes") } icon: { Image(systemName: "list.bullet").font(Self.glyph) }
            .font(.body.weight(.semibold))
            .padding(.horizontal, 16)
            
            .frame(minHeight: 44)
            .glassEffect(.clear.interactive(), in: .capsule)
        }
      }
      .buttonStyle(.plain)
      .foregroundStyle(.white)
      .accessibilityLabel(Text("Player_Episodes"))
      .accessibilityIdentifier("player.episodes.open")
    }
  }

  private func openEpisodes() {
    Journal.log("player", "episodes open portrait=\(isPhonePortrait)")
    wasPlayingBeforeEpisodes = playerManager.isPlaying
    playerManager.player.pause()
    showsEpisodes = true
  }

  private func closeEpisodes(resume: Bool) {
    showsEpisodes = false
    if resume, wasPlayingBeforeEpisodes { playerManager.player.play() }
    controlsInteraction()
  }

  private var phoneEpisodesOpen: Bool {
#if os(iOS)
    showsEpisodes && isPhone
#else
    false
#endif
  }

  /// The upright episodes sheet is open: the video sits at the top.
  private var phoneSheetOpen: Bool { showsEpisodes && isPhonePortrait }

  /// Phone held upright (the player is the one screen of a phone that rotates).
  private var isPhonePortrait: Bool {
#if os(iOS)
    isPhone && verticalSizeClass == .regular
#else
    false
#endif
  }

#if os(iOS)
  /// Phone: turns the video to landscape and back even with the rotation lock on (YouTube's button).
  @ViewBuilder
  private var rotateButton: some View {
    if isPhone {
      Button { toggleRotation() } label: {
        Image(systemName: isPhonePortrait ? "arrow.up.left.and.arrow.down.right" : "arrow.down.right.and.arrow.up.left")
          .font(Self.glyph)
          .frame(width: 44, height: 44)
          .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .foregroundStyle(.white)
      .accessibilityLabel(Text("Player_Rotate"))
      .accessibilityIdentifier("player.rotate")
    }
  }

  private func toggleRotation() {
    Journal.log("player", "rotate from portrait=\(isPhonePortrait)")
    let target: UIInterfaceOrientationMask = isPhonePortrait ? .landscapeRight : .portrait
    forcedOrientation = target
    AppDelegate.orientationLock = target
    requestOrientation(target)
    controlsInteraction()
  }

  /// The phone is now physically held the way the button turned it: rotating freely again is safe.
  private func releaseForcedOrientationIfHeld() {
    guard let forced = forcedOrientation else { return }
    let device = UIDevice.current.orientation
    let held = forced == .portrait ? device == .portrait : device.isLandscape
    guard held else { return }
    forcedOrientation = nil
    AppDelegate.orientationLock = .allButUpsideDown
    requestOrientation(.allButUpsideDown)
  }
#endif

  /// The panel plus a tap-catcher over the video that closes it (landscape and iPad; an upright phone uses a sheet).
  @ViewBuilder
  var episodesPanelOverlay: some View {
    if showsEpisodes, isPhonePortrait {
      // Phone upright: a sheet over the lower 57 %, the video stays visible above it; a tap on the video or a swipe
      // down closes it.
      GeometryReader { proxy in
        VStack(spacing: 0) {
          Color.clear
            .contentShape(Rectangle())
            .onTapGesture { closeEpisodes(resume: true) }
            .accessibilityHidden(true)
          PlayerEpisodesPanel(manager: playerManager,
                              onClose: { closeEpisodes(resume: false) },
                              onOpenShow: { openShowPage() },
                              compact: true, asSheet: true)
          .frame(height: EpisodesSheetLayout.sheetHeight(height: proxy.size.height, width: proxy.size.width))
          .swipeToClose(.bottom) { closeEpisodes(resume: true) }
        }
      }
      .ignoresSafeArea(edges: .bottom)
      .motionTransition(.move(edge: .bottom).combined(with: .opacity))
    } else if showsEpisodes {
      GeometryReader { proxy in
        HStack(spacing: 0) {
          Color.clear
            .contentShape(Rectangle())
            .onTapGesture { closeEpisodes(resume: true) }
            .accessibilityHidden(true)
          PlayerEpisodesPanel(manager: playerManager,
                              onClose: { closeEpisodes(resume: false) },
                              onOpenShow: { openShowPage() },
                              compact: isPhone)
            .frame(width: min(370, proxy.size.width * 0.9))
            .padding(12)
            .padding(.top, 20)   // clear of the status bar
            .swipeToClose(.trailing) { closeEpisodes(resume: true) }
        }
        .background(Color.black.opacity(0.25))
      }
      .ignoresSafeArea(edges: [.top, .bottom])
      .motionTransition(.move(edge: .trailing).combined(with: .opacity))
    }
  }

  /// Closes the player (the position is stored on the way out) and opens the show at its episodes. A Mac player
  /// window watches its own navigation for this push and hands the show to the main window.
  private func openShowPage() {
    guard let show = playerManager.showId else { return }
    showsEpisodes = false
    navigationState.player = nil
    navigationState.push(.episodes(show))
  }

  private static func clock(_ seconds: TimeInterval) -> String {
    let total = Int(seconds.rounded(.up))
    return String(format: "%d:%02d", total / 60, total % 60)
  }

  /// Quality, audio, subtitles, speed, the next episode and the sleep timer: one menu, as in the mockup.
  var settingsMenu: some View {
    Menu {
      Button { playerManager.startOver() } label: {
        Label("Player_StartOver", systemImage: "gobackward")
      }
      .accessibilityIdentifier("player.settings.startOver")
      if !playerManager.qualities.isEmpty {
        Menu {
          Picker(selection: Binding(get: { playerManager.selectedQuality },
                                    set: { playerManager.selectQuality($0) })) {
            Text("Quality_Auto").tag(String?.none)
            ForEach(playerManager.qualities, id: \.self) { Text($0).tag(String?.some($0)) }
          } label: { EmptyView() }
          .pickerStyle(.inline)
        } label: {
          Label("Player_Settings_Quality", systemImage: "4k.tv")
          Text(playerManager.selectedQuality ?? String(localized: "Quality_Auto"))
        }
      }
      // The dubs by studio (the system's own button says «Русский» five times), then the subtitles (the same names as
      // AVKit's button, but in our one menu). A pick here or in AVKit's button is remembered for the title.
      if playerManager.audioOptions.count > 1 { audioMenu }
      if !playerManager.subtitleOptions.isEmpty { subtitlesMenu }
      Menu {
        Picker(selection: Binding(get: { playerManager.playbackSpeed },
                                  set: { playerManager.setPlaybackSpeed($0) })) {
          ForEach(PlaybackSpeedPreference.speeds, id: \.self) { Text(PlayerManager.speedName($0)).tag($0) }
        } label: { EmptyView() }
        .pickerStyle(.inline)
      } label: {
        Label("Player_Settings_Speed", systemImage: "gauge.with.dots.needle.33percent")
        Text(PlayerManager.speedName(playerManager.playbackSpeed))
      }
      Section {
        if playerManager.hasNextEpisode {
          Toggle(isOn: $autoplayNext) {
            Label("Player_Settings_Autoplay", systemImage: "forward.end")
          }
          .accessibilityIdentifier("player.autoplay")
        }
        sleepTimerOptions
      }
    } label: {
      Image(systemName: "slider.horizontal.3")
        .font(Self.glyph)
        .frame(width: 44, height: 44)
        .contentShape(Rectangle())
        .glassEffect(buttonGlass, in: .circle)
    }
    // Only our glass circle: a Mac drew its popup bezel and a chevron beside it.
    .menuStyle(.button)
    .buttonStyle(.plain)
    .menuIndicator(.hidden)
    .foregroundStyle(.white)
    .accessibilityIdentifier("player.settings")
    .accessibilityLabel(Text("Player_Settings"))
  }

  /// «Озвучка»: the same group as the Apple TV transport bar, languages as sections, a check at the one playing.
  var audioMenu: some View {
    let input = PlayerMenuInput(audioTracks: playerManager.audioOptions, selectedAudio: playerManager.selectedAudio)
    let items = PlayerTransportMenu.groups(for: input).first { $0.kind == .audio }?.items ?? []
    let selection = Binding<Int?>(get: { playerManager.selectedAudio }, set: { if let index = $0 { playerManager.selectAudio(index) } })
    return Menu {
      // An inline picker per language: its title is the section's heading in the menu.
      ForEach(Self.sections(of: items), id: \.title) { section in
        Picker(selection: selection) {
          ForEach(section.items) { item in
            if case .audio(let index) = item.action {
              Text(verbatim: Self.audioTitle(item)).tag(Int?.some(index))
                .accessibilityIdentifier("player.settings.audio.\(index)")
            }
          }
        } label: {
          Text(verbatim: section.title)
        }
        .pickerStyle(.inline)
      }
    } label: {
      Label("Player_Settings_Audio", systemImage: "waveform")
      Text(verbatim: items.first(where: \.isChecked).map(Self.audioTitle) ?? "")
    }
    .accessibilityIdentifier("player.settings.audio")
  }

  /// «Субтитры»: the same group as the Apple TV transport bar, «Выкл» first, a check at the ones shown.
  var subtitlesMenu: some View {
    let input = PlayerMenuInput(subtitleTracks: playerManager.subtitleOptions, selectedSubtitle: playerManager.selectedSubtitle)
    let items = PlayerTransportMenu.groups(for: input).first { $0.kind == .subtitles }?.items ?? []
    let selection = Binding<Int?>(get: { playerManager.selectedSubtitle }, set: { playerManager.selectSubtitle($0) })
    return Menu {
      Picker(selection: selection) {
        ForEach(items) { item in
          if case .subtitle(let index) = item.action {
            Text(verbatim: Self.subtitleTitle(item)).tag(index)
              .accessibilityIdentifier(index.map { "player.settings.subtitles.\($0)" } ?? "player.settings.subtitles.off")
          }
        }
      } label: { EmptyView() }
      .pickerStyle(.inline)
    } label: {
      Label("Player_Settings_Subtitles", systemImage: "captions.bubble")
      Text(verbatim: items.first(where: \.isChecked).map(Self.subtitleTitle) ?? Self.subtitlesOffTitle)
    }
    .accessibilityIdentifier("player.settings.subtitles")
  }

  private static var subtitlesOffTitle: String { String(localized: "Player_Settings_Off") }

  private static func subtitleTitle(_ item: PlayerMenuItem) -> String {
    if case .subtitleTrack(let title) = item.title { return title }
    return subtitlesOffTitle
  }

  /// Items under their headings, in order; "" for items without one.
  private static func sections(of items: [PlayerMenuItem]) -> [(title: String, items: [PlayerMenuItem])] {
    var sections: [(title: String, items: [PlayerMenuItem])] = []
    for item in items {
      let title: String = if case .language(let name) = item.section { name } else { "" }
      if let last = sections.indices.last, sections[last].title == title { sections[last].items.append(item) } else {
        sections.append((title, [item]))
      }
    }
    return sections
  }

  private static func audioTitle(_ item: PlayerMenuItem) -> String {
    if case .audioTrack(let title) = item.title { return title }
    return ""
  }

  /// Sleep timer: fixed durations, "until the end of the episode / movie" and off.
  var sleepTimerOptions: some View {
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
      Label("Player_SleepTimer", systemImage: "moon.zzz")
      Text(playerManager.sleepTimer.isActive ? "Player_Settings_On" : "Player_Settings_Off")
    }
    .accessibilityIdentifier("player.sleepTimer")
  }

  /// A running sleep timer shows its countdown beside the menu; a tap offers to switch it off.
  @ViewBuilder
  var sleepTimerBadge: some View {
    if playerManager.sleepTimer.isActive {
      Menu {
        Button(role: .destructive) { playerManager.setSleepTimer(nil) } label: { Text("Player_SleepTimer_Off") }
      } label: {
        HStack(spacing: 6) {
          Image(systemName: "moon.zzz.fill")
          if let deadline = playerManager.sleepTimer.deadline {
            TimelineView(.periodic(from: .now, by: 1)) { context in
              Text(Self.clock(max(deadline.timeIntervalSince(context.date), 0)))
                .monospacedDigit()
            }
          }
        }
        .font(.body.weight(.semibold))
        .padding(.horizontal, 12)
        .frame(minHeight: 44)
        .glassEffect(.clear.interactive(), in: .capsule)
      }
      .foregroundStyle(.white)
      .accessibilityIdentifier("player.sleepTimer.active")
      .accessibilityLabel(Text("Player_SleepTimer"))
    }
  }

  /// The item ended with nothing to continue with (the "next episode" card, if any, takes precedence).
  private var showsEndCard: Bool {
    playerManager.playbackEnded && playerManager.nextEpisodeOffer == nil && !playerManager.isPictureInPictureActive
  }

  /// "Start over" capsule, "next episode" card and end card, above the native transport bar. Only they take touches.
  var bottomOverlays: some View {
    VStack(alignment: cardsAtTop ? .center : .trailing, spacing: 12) {
      if !cardsAtTop { Spacer(minLength: 0) }
      if showsEndCard {
        PlayerEndCard(isEpisode: playerManager.isPlayingEpisode,
                      onNextEpisode: playerManager.hasNextEpisode ? { playerManager.playNextEpisodeFromEndCard() } : nil,
                      onReplay: { playerManager.replay() },
                      onClose: { dismiss() })
          .motionTransition(.move(edge: .trailing).combined(with: .opacity))
      } else if let offer = playerManager.nextEpisodeOffer {
        PlayerNextEpisodeCard(offer: offer, compact: cardsAtTop,
                              onWatchNow: { playerManager.watchNextEpisodeNow() },
                              onCancel: { playerManager.dismissNextEpisodeOffer() })
          .motionTransition(.move(edge: .trailing).combined(with: .opacity))
      } else if let offer = playerManager.resumeOffer, !playerManager.isPictureInPictureActive {
        PlayerResumeOfferCard(position: offer,
                              onResume: { playerManager.acceptResumeOffer() },
                              onDismiss: { playerManager.dismissResumeOffer() })
          .motionTransition(.move(edge: .trailing).combined(with: .opacity))
      }
      // «С начала» is no floating capsule on iOS / Mac (it crowded the controls): it is the first item of ⚙.
    }
    .frame(maxWidth: cardsAtTop ? 340 : .infinity, maxHeight: .infinity,
           alignment: cardsAtTop ? .top : .bottomTrailing)
    .frame(maxWidth: .infinity, alignment: cardsAtTop ? .center : .trailing)
    .padding(.trailing, cardsAtTop ? 0 : edgeTrailing)
    // On the line of AVKit's top row (✕, volume).
    .padding(.top, cardsAtTop ? 24 : 0)
    // Over the controls row (kept in place while the row is hidden, so cards do not jump).
    .padding(.bottom, cardsAtTop ? 0 : metrics.showsPlayerOverlays ? controlsBottom + Self.controlsRowRoom : 110)
  }

  /// A phone on its side has no room for the cards between AVKit's ⟲ ▶ ⟳ and its bottom block: they go to the top
  /// middle, between AVKit's ✕ / PiP / AirPlay and its volume button.
  private var cardsAtTop: Bool { isPhone && !isPhonePortrait }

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

}
