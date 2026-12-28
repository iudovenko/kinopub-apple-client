//
//  TVUpNextProposal.swift
//  KinoPubAppleClient
//
//  Apple TV: the system «Up Next» card in the last seconds of an episode that has a next one (AVContentProposal on
//  the playing AVPlayerItem, our SwiftUI card in an AVContentProposalViewController). When it comes is
//  `UpNextProposalPolicy`; what it does is PlayerManager's: «Смотреть сейчас» goes the usual next-episode way,
//  «Отмена» / Menu is the countdown card's «Отмена» (the credits play on, the end card follows). The automatic
//  switch at the end stays with `handlePlaybackEnded`: AVKit never accepts on its own. Without a card the transport
//  bar keeps its «Следующая серия» action (TVPlayerSlots).
//

#if os(tvOS)
import AVKit
import SwiftUI
import KinoPubBackend
import KinoPubUI
import KinoPubPlayer

@MainActor
final class TVUpNextProposals: NSObject, @preconcurrency AVPlayerViewControllerDelegate {
  /// The card came up or went: the transport bar's actions follow.
  var onChange: () -> Void = {}
  private weak var manager: PlayerManager?
  private weak var controller: AVPlayerViewController?
  private let card = TVUpNextProposalController()

  /// What the playing item's proposal was built from: rebuilt only when this changes.
  private struct Installed: Equatable {
    let generation: Int
    let transitionTime: TimeInterval
    let title: String
    let hasImage: Bool
  }
  private var installed: Installed?
  private weak var installedItem: AVPlayerItem?
  /// The episode (item generation) whose card is on screen.
  private var presentedGeneration: Int?
  /// The episode whose card was closed («Отмена», or no autoplay near the end): its proposal is taken off the item,
  /// or AVKit shows the card again when the item ends. Back when the offer is re-armed (a seek out of the window).
  private var withdrawnGeneration: Int?
  private var image: (url: String, image: UIImage)?
  private var imageTask: Task<Void, Never>?

  func install(on controller: AVPlayerViewController, manager: PlayerManager) {
    self.controller = controller
    self.manager = manager
    controller.delegate = self
    card.onWatch = { [weak self] in self?.card.dismissContentProposal(for: .accept, animated: true) }
    card.onCancel = { [weak self] in self?.cancel() }
    controller.contentProposalViewController = card
  }

  func update(manager: PlayerManager) {
    // The episode changed under the card (the automatic switch at the end): the card goes.
    if let presentedGeneration, presentedGeneration != manager.itemGeneration {
      self.presentedGeneration = nil
      card.dismissContentProposal(for: .defer, animated: true)
    }
    // Without autoplay the card leaves just before the end and the end card takes over: dismissed after the end,
    // AVKit would start the episode again from 0:00.
    if presentedGeneration == manager.itemGeneration, let offer = manager.nextEpisodeOffer, !offer.autoplay,
       offer.secondsLeft <= 2 {
      close(manager: manager)
    }
    if withdrawnGeneration != nil, withdrawnGeneration != manager.itemGeneration
        || (manager.nextEpisodeOffer == nil && !manager.nextOfferDismissed && !manager.playbackEnded) {
      withdrawnGeneration = nil
      installed = nil
    }
    guard let item = manager.player.currentItem, withdrawnGeneration == nil else { return }
    guard let plan = UpNextProposalPolicy.plan(Self.input(manager)), let next = manager.upNext else {
      if installedItem === item, item.nextContentProposal != nil, presentedGeneration == nil {
        item.nextContentProposal = nil
      }
      installed = nil
      return
    }
    // Once shown the proposal stays as it is.
    guard presentedGeneration == nil else { return }
    let thumbnail = Self.thumbnail(of: next)
    let preview = thumbnail.flatMap { url in image?.url == url ? image?.image : nil }
    let title = Self.title(of: next)
    let wanted = Installed(generation: manager.itemGeneration, transitionTime: plan.transitionTime, title: title,
                           hasImage: preview != nil)
    guard wanted != installed || installedItem !== item else { return }
    let proposal = AVContentProposal(contentTimeForTransition: CMTime(seconds: plan.transitionTime, preferredTimescale: 600),
                                     title: title, previewImage: preview)
    proposal.automaticAcceptanceInterval = .nan
    proposal.metadata = Self.metadata(title: title, show: manager.catalogTitle)
    item.nextContentProposal = proposal
    installed = wanted
    installedItem = item
    card.show(manager: manager)
    if let thumbnail, preview == nil { loadImage(thumbnail) }
  }

  /// The transport bar's «Следующая серия» stays away while the card is up, and in the first seconds of the
  /// countdown while it is about to come; if AVKit has not shown it by then, the action is back.
  func hidesNextEpisodeAction(manager: PlayerManager) -> Bool {
    if presentedGeneration == manager.itemGeneration { return true }
    guard installed?.generation == manager.itemGeneration, installedItem === manager.player.currentItem,
          let offer = manager.nextEpisodeOffer else { return false }
    return TimeInterval(offer.secondsLeft) > manager.countdown.leadTime - 3
  }

  private func cancel() {
    guard let manager else { return }
    manager.dismissNextEpisodeOffer()
    close(manager: manager)
    onChange()
  }

  /// Takes the card down before the end. `.defer`: the credits play on (`.reject` would close the player, and a
  /// `.defer` after the end would start the episode again).
  private func close(manager: PlayerManager) {
    presentedGeneration = nil
    withdrawnGeneration = manager.itemGeneration
    if installedItem === manager.player.currentItem { manager.player.currentItem?.nextContentProposal = nil }
    card.dismissContentProposal(for: .defer, animated: true)
  }

  // MARK: - AVPlayerViewControllerDelegate

  func playerViewController(_ playerViewController: AVPlayerViewController, shouldPresent proposal: AVContentProposal) -> Bool {
    guard let manager, !manager.nextOfferDismissed, !manager.playbackEnded, manager.upNext != nil,
          UpNextProposalPolicy.plan(Self.input(manager)) != nil else { return false }
    presentedGeneration = manager.itemGeneration
    onChange()
    return true
  }

  func playerViewController(_ playerViewController: AVPlayerViewController, didAccept proposal: AVContentProposal) {
    presentedGeneration = nil
    manager?.acceptNextProposal()
    onChange()
  }

  func playerViewController(_ playerViewController: AVPlayerViewController, didReject proposal: AVContentProposal) {
    presentedGeneration = nil
    manager?.dismissNextEpisodeOffer()
    onChange()
  }

  // MARK: - Building

  static func input(_ manager: PlayerManager) -> UpNextProposalInput {
    UpNextProposalInput(isEpisode: manager.isPlayingEpisode, hasNextEpisode: manager.upNext != nil,
                        duration: manager.currentDuration, leadTime: manager.countdown.leadTime,
                        isPictureInPictureActive: manager.isPictureInPictureActive,
                        sleepTimerBlocksAutoplay: manager.sleepTimer.blocksAutoplay)
  }

  /// «С2 · Э5 · Шторм».
  static func title(of next: PlayerManager.UpNext) -> String {
    UpNextProposalPolicy.title(episodeLabel: next.season.map { EpisodeLabel.short(season: $0, episode: next.episode) },
                               name: next.title,
                               fallback: String(localized: "Player_EpisodeNumber \(next.episode)"))
  }

  static func thumbnail(of next: PlayerManager.UpNext) -> String? {
    guard let url = (next.item as? Episode)?.thumbnail, !url.isEmpty else { return nil }
    return url
  }

  private static func metadata(title: String, show: String?) -> [AVMetadataItem] {
    func item(_ identifier: AVMetadataIdentifier, _ value: String) -> AVMetadataItem {
      let item = AVMutableMetadataItem()
      item.identifier = identifier
      item.value = value as NSString
      item.extendedLanguageTag = "und"
      return item.copy() as! AVMetadataItem
    }
    var items = [item(.commonIdentifierTitle, title)]
    if let show, !show.isEmpty { items.append(item(.commonIdentifierDescription, show)) }
    return items
  }

  /// The next episode's frame, for the proposal (its image is fixed at creation: it is built again once loaded).
  private func loadImage(_ url: String) {
    guard imageTask == nil, let address = URL(string: url) else { return }
    imageTask = Task { [weak self] in
      let data = try? await URLSession.shared.data(from: address).0
      guard let self else { return }
      self.imageTask = nil
      guard let data, let loaded = UIImage(data: data) else { return }
      self.image = (url, loaded)
      if let manager = self.manager { self.update(manager: manager) }
    }
  }
}

/// The card's controller: the video stays full screen behind it (the credits keep playing), the card sits low on
/// the right. Menu is «Отмена».
final class TVUpNextProposalController: AVContentProposalViewController {
  var onWatch: () -> Void = {}
  var onCancel: () -> Void = {}
  private var host: UIHostingController<AnyView>?

  func show(manager: PlayerManager) {
    let view = TVUpNextCard(manager: manager, onWatch: { [weak self] in self?.onWatch() },
                            onCancel: { [weak self] in self?.onCancel() })
    if let host {
      host.rootView = AnyView(view)
    } else {
      host = UIHostingController(rootView: AnyView(view))
    }
    if isViewLoaded { attachHost() }
  }

  override func viewDidLoad() {
    super.viewDidLoad()
    view.backgroundColor = .clear
    attachHost()
  }

  private func attachHost() {
    guard let host, host.parent == nil else { return }
    host.view.backgroundColor = .clear
    addChild(host)
    host.view.frame = view.bounds
    host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    view.addSubview(host.view)
    host.didMove(toParent: self)
  }

  override var preferredPlayerViewFrame: CGRect { view.bounds }

  override var preferredFocusEnvironments: [any UIFocusEnvironment] { host.map { [$0] } ?? [] }

  override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
    if presses.contains(where: { $0.type == .menu }) {
      onCancel()
    } else {
      super.pressesBegan(presses, with: event)
    }
  }
}

/// «Следующая серия»: the next episode's frame, «С2 · Э5 · Название», the countdown when it starts by itself, and
/// «Смотреть сейчас» / «Отмена».
private struct TVUpNextCard: View {
  @ObservedObject var manager: PlayerManager
  var onWatch: () -> Void
  var onCancel: () -> Void

  private enum Action { case watch, cancel }
  @FocusState private var focus: Action?

  var body: some View {
    if let next = manager.upNext {
      HStack(alignment: .top, spacing: Layout.spacing) {
        still(next)
        VStack(alignment: .leading, spacing: 10) {
          heading
            .font(.callout.weight(.semibold))
            .foregroundStyle(.secondary)
          Text(TVUpNextProposals.title(of: next))
            .font(.headline)
            .lineLimit(2)
            .accessibilityIdentifier("player.upNext.title")
          HStack(spacing: 24) {
            Button(action: onWatch) { Label("Player_WatchNow", systemImage: "play.fill").lineLimit(1) }
              .focused($focus, equals: .watch)
              .accessibilityIdentifier("player.upNext.watch")
            Button(action: onCancel) { Text("Player_Cancel").lineLimit(1) }
              .focused($focus, equals: .cancel)
              .accessibilityIdentifier("player.upNext.cancel")
          }
          .padding(.top, 8)
          .focusSection()
        }
        .frame(width: Layout.textWidth, alignment: .leading)
      }
      .padding(Layout.padding)
      .glassEffect(.regular, in: RoundedRectangle(cornerRadius: Layout.radius, style: .continuous))
      .defaultFocus($focus, .watch)
      .accessibilityElement(children: .contain)
      .accessibilityIdentifier("player.upNext")
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
      .padding(.trailing, Layout.trailing)
      .padding(.bottom, Layout.bottom)
    }
  }

  /// «Следующая серия через 22 с» while it starts by itself, else «Следующая серия».
  @ViewBuilder private var heading: some View {
    if let offer = manager.nextEpisodeOffer, offer.autoplay {
      Text("Player_NextIn \(offer.secondsLeft)")
        .monospacedDigit()
        .contentTransition(.numericText(countsDown: true))
        .accessibilityIdentifier("player.upNext.countdown")
    } else {
      Text("Player_NextEpisode")
    }
  }

  private func still(_ next: PlayerManager.UpNext) -> some View {
    AsyncImage(url: TVUpNextProposals.thumbnail(of: next).flatMap(URL.init(string:))) { image in
      image.resizable().aspectRatio(contentMode: .fill)
    } placeholder: {
      Color.white.opacity(0.08)
    }
    .frame(width: Layout.stillWidth, height: Layout.stillWidth * 9 / 16)
    .clipShape(RoundedRectangle(cornerRadius: Layout.stillRadius, style: .continuous))
  }

  /// The TV card's own sizes (tvOS only, like the episodes panel's in TVPlayerSlots).
  private enum Layout {
    static let stillWidth: CGFloat = 400
    static let stillRadius: CGFloat = 16
    static let textWidth: CGFloat = 640
    static let spacing: CGFloat = 32
    static let padding: CGFloat = 32
    static let radius: CGFloat = 40
    static let trailing: CGFloat = 90
    static let bottom: CGFloat = 80
  }
}
#endif
