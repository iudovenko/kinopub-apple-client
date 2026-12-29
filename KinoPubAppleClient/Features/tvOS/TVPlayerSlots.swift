//
//  TVPlayerSlots.swift
//  KinoPubAppleClient
//
//  The title player's own items in the Apple TV transport bar (docs/specs/tvos.md §1.5): the shared
//  PlayerTransportMenu / PlayerPrompts drawn as UIMenu / UIAction, one level deep as AVKit wants. No logic of its
//  own: what to offer comes from KinoPubPlayer, what to do from PlayerManager.
//

#if os(tvOS)
import AVKit
import SwiftUI
import KinoPubUI
import KinoPubPlayer

@MainActor
final class TVPlayerSlots {
  var onOpenShow: () -> Void = {}
  private weak var manager: PlayerManager?
  private weak var controller: AVPlayerViewController?
  /// What is on screen: reassigning closes an open menu, so the bar is rebuilt only when this changes.
  private var shownGroups: [PlayerMenuGroup]?
  private var shownPrompt: PlayerPrompt??
  /// Whether the info card under the video offers the next episode (TVPlayerSlots+Info).
  var infoOffersNext: Bool?

  func install(on controller: AVPlayerViewController, manager: PlayerManager) {
    self.controller = controller
    self.manager = manager
    // The system speed control (it follows the player's default rate, which the manager stores).
    controller.speeds = PlaybackSpeedPreference.speeds.map {
      AVPlaybackSpeed(rate: $0, localizedName: PlayerManager.speedName($0))
    }
    installInfo(on: controller, manager: manager)
    update(controller, manager: manager)
  }

  func update(_ controller: AVPlayerViewController, manager: PlayerManager) {
    let groups = PlayerTransportMenu.groups(for: Self.input(from: manager))
    if groups != shownGroups {
      shownGroups = groups
      controller.transportBarCustomMenuItems = groups.map(menu)
    }
    updateInfo(controller, manager: manager)
    let prompt = PlayerPrompts.current(PlayerPromptInput(resumedFrom: manager.resumedFrom,
                                                         hasNextOffer: manager.nextEpisodeOffer != nil,
                                                         playbackEnded: manager.playbackEnded,
                                                         hasNextEpisode: manager.hasNextEpisode,
                                                         resumeOffer: manager.resumeOffer))
    if shownPrompt == nil || shownPrompt! != prompt {
      shownPrompt = .some(prompt)
      controller.contextualActions = prompt.map(actions) ?? []
    }
  }

  static func input(from manager: PlayerManager) -> PlayerMenuInput {
    PlayerMenuInput(qualities: manager.qualities,
                    selectedQuality: manager.selectedQuality,
                    speeds: PlaybackSpeedPreference.speeds,
                    speed: manager.playbackSpeed,
                    includesSpeed: false,
                    sleepTimer: manager.sleepTimer.option,
                    isEpisode: manager.isPlayingEpisode,
                    hasEpisodes: manager.showId != nil,
                    hasNextEpisode: manager.hasNextEpisode,
                    autoplayNext: manager.autoplayEnabled,
                    audioTracks: manager.audioOptions,
                    selectedAudio: manager.selectedAudio,
                    subtitleTracks: manager.subtitleOptions,
                    selectedSubtitle: manager.selectedSubtitle)
  }

  // MARK: - Drawing

  private func menu(_ group: PlayerMenuGroup) -> UIMenuElement {
    let menu = UIMenu(title: Self.title(group.title), image: UIImage(systemName: Self.symbol(group.kind)),
                      identifier: Self.identifier(group.kind), children: sections(of: group.items))
    // The bar says which dub plays and which subtitles show without opening the menu.
    if group.kind == .audio || group.kind == .subtitles { menu.subtitle = group.items.first(where: \.isChecked).map { Self.title($0.title) } }
    if group.isActive { menu.subtitle = String(localized: "Player_Settings_On") }
    return menu
  }

  private static func identifier(_ kind: PlayerMenuGroup.Kind) -> UIMenu.Identifier? {
    switch kind {
    case .audio: UIMenu.Identifier("player.audio")
    case .subtitles: UIMenu.Identifier("player.subtitles")
    default: nil
    }
  }

  /// Items under their headings (languages), in place: AVKit shows inline menus as sections.
  private func sections(of items: [PlayerMenuItem]) -> [UIMenuElement] {
    var names: [PlayerMenuSection?] = []
    for item in items where !names.contains(item.section) { names.append(item.section) }
    guard names.contains(where: { $0 != nil }) else { return items.map(action) }
    return names.map { name in
      UIMenu(title: name.map(Self.title) ?? "", options: .displayInline, children: items.filter { $0.section == name }.map(action))
    }
  }

  private func action(_ item: PlayerMenuItem) -> UIAction {
    UIAction(title: Self.title(item.title),
             attributes: item.isDestructive ? .destructive : [],
             state: item.isChecked ? .on : .off) { [weak self] _ in
      self?.perform(item.action)
    }
  }

  private func actions(_ prompt: PlayerPrompt) -> [UIAction] {
    switch prompt {
    case .startOver:
      return [UIAction(title: String(localized: "Player_StartOver")) { [weak self] _ in self?.manager?.startOver() }]
    case .resumeOffer(let position):
      let clock = MediaItemDescriptionCard.clock(position)
      return [UIAction(title: String(localized: "Player_ResumeFrom \(clock)"),
                       identifier: UIAction.Identifier("player.resumeOffer")) { [weak self] _ in
        self?.manager?.acceptResumeOffer()
      }]
    case .nextEpisode:
      return [UIAction(title: String(localized: "Player_NextEpisode")) { [weak self] _ in
        self?.manager?.watchNextEpisodeNow()
      }]
    case .endCard(let canPlayNext):
      var list = [UIAction(title: String(localized: "Player_WatchAgain")) { [weak self] _ in self?.manager?.replay() }]
      if canPlayNext {
        list.append(UIAction(title: String(localized: "Player_NextEpisode")) { [weak self] _ in
          self?.manager?.playNextEpisodeFromEndCard()
        })
      }
      return list
    }
  }

  private func perform(_ action: PlayerMenuAction) {
    guard let manager else { return }
    switch action {
    case .quality(let quality): manager.selectQuality(quality)
    case .speed(let rate): manager.setPlaybackSpeed(rate)
    case .audio(let index): manager.selectAudio(index)
    case .subtitle(let index): manager.selectSubtitle(index)
    case .sleepTimer(let option): manager.setSleepTimer(option)
    case .showEpisodes: showEpisodes()
    case .nextEpisode: manager.skipToNextEpisode()  // mid-episode it keeps the position, not "watched"
    case .autoplay(let on):
      UserDefaults.standard.set(on, forKey: PlayerManager.autoplayDefaultsKey)
      // Not published: redraw now so the check mark follows.
      if let controller { update(controller, manager: manager) }
    }
  }

  /// The episodes list over the video (the shared panel). Not full screen: that would take the player off screen
  /// and pause it.
  private func showEpisodes() {
    guard let manager, let controller else { return }
    manager.loadEpisodesForPanel()
    weak var host: UIViewController?
    let close: () -> Void = { host?.dismiss(animated: true) }
    // The one-line header: Back closes the panel (no «Готово»), «Страница сериала» sits beside the title.
    let panel = PlayerEpisodesPanel(manager: manager, onClose: close,
                                    onOpenShow: { [weak self] in close(); self?.onOpenShow() }, compact: true)
      .frame(width: 760)
      .padding(60)
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
    let hosting = UIHostingController(rootView: panel)
    hosting.view.backgroundColor = UIColor.black.withAlphaComponent(0.55)
    hosting.modalPresentationStyle = .overFullScreen
    host = hosting
    // After the transport menu has gone, from whatever is on top (the player is embedded, not presented).
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
      var top = controller.view.window?.rootViewController ?? controller
      while let next = top.presentedViewController, !next.isBeingDismissed { top = next }
      top.present(hosting, animated: true)
    }
  }

  // MARK: - Words

  static func title(_ section: PlayerMenuSection) -> String {
    switch section {
    case .language(let name): name
    }
  }

  static func title(_ title: PlayerMenuTitle) -> String {
    switch title {
    case .quality: String(localized: "Player_Settings_Quality")
    case .speed: String(localized: "Player_Settings_Speed")
    case .sleepTimer: String(localized: "Player_SleepTimer")
    case .episodes: String(localized: "Player_Episodes")
    case .qualityAuto: String(localized: "Quality_Auto")
    case .qualityLabel(let label): label
    case .speedValue(let rate): PlayerManager.speedName(rate)
    case .sleepMinutes(let minutes): String(localized: "Player_SleepTimer_Minutes \(minutes)")
    case .sleepEndEpisode: String(localized: "Player_SleepTimer_EndEpisode")
    case .sleepEndMovie: String(localized: "Player_SleepTimer_EndMovie")
    case .sleepOff: String(localized: "Player_SleepTimer_Off")
    case .allEpisodes: String(localized: "Player_Episodes")
    case .nextEpisode: String(localized: "Player_NextEpisode")
    case .autoplay: String(localized: "Player_Settings_Autoplay")
    case .audio: String(localized: "Player_Settings_Audio")
    case .audioTrack(let title): title
    case .subtitles: String(localized: "Player_Settings_Subtitles")
    case .subtitlesOff: String(localized: "Player_Settings_Off")
    case .subtitleTrack(let title): title
    }
  }

  private static func symbol(_ kind: PlayerMenuGroup.Kind) -> String {
    switch kind {
    // Not the waveform: the system's own audio button beside it has that one.
    case .audio: "person.wave.2"
    case .subtitles: "text.bubble"  // the system subtitles button has captions.bubble
    case .quality: "sparkles.tv"
    case .speed: "gauge.with.dots.needle.67percent"
    case .sleepTimer: "moon.zzz"
    case .episodes: "list.bullet.rectangle"
    }
  }
}
#endif
