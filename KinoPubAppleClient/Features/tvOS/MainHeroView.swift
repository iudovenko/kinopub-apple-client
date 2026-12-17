//
//  MainHeroView.swift
//  KinoPubAppleClient
//
//  Apple TV Home's hero (docs/specs/tvos.md §1.2, board 1): the latest «Продолжить» title over full-width art that
//  fades to the left and down, with «Продолжить» in focus on launch and «О сериале» beside it.
//  Reuses the Continue item's caption, ratings and progress line; opening goes through Home's `continueOpen`.
//

#if os(tvOS)
import SwiftUI
import KinoPubUI
import KinoPubBackend

struct MainHeroView: View {
  let continueModel: ContinueWatchingModel
  @Environment(\.continueOpen) private var open
  @Environment(NavigationState.self) private var navigationState
  @Environment(\.screenInset) private var screenInset
  @FocusState private var focus: HeroButton?
  @State private var isOpening = false
  @State private var didTakeFocus = false

  private enum HeroButton: Hashable { case primary, about }
  /// The feed's top padding plus the tab bar's safe area above the hero.
  private static let riseUnderTabs: CGFloat = 260

  var body: some View {
    if let item = continueModel.items.first {
      ZStack(alignment: .bottomLeading) {
        art(item)
        text(item)
          .padding(.leading, screenInset)
          .padding(.bottom, 40)
      }
      .frame(height: 760, alignment: .bottom)
      .frame(maxWidth: .infinity)
      .defaultFocus($focus, .primary)
      .task {
        // The system starts in the tab bar; Home's first screen hands the focus to «Продолжить» once (board 1).
        // The tab bar may still be settling and refuse the first request: asks a few times, and stops once the focus
        // is in the hero (where the user's own press would also have put it).
        guard !didTakeFocus else { return }
        didTakeFocus = true
        for _ in 0..<8 where focus == nil {
          try? await Task.sleep(for: .milliseconds(250))
          focus = .primary
        }
      }
    }
  }

  private func art(_ item: ContinueItem) -> some View {
    CachedImage(url: URL(string: item.entry.media?.thumbnail ?? item.entry.item.posters?.wide
                         ?? item.entry.item.posters?.medium ?? "")) { phase in
      if case .success(let image) = phase { image.resizable().scaledToFill() } else { Color.KinoPub.skeleton }
    }
    // Taller than the hero: the art runs up under the tab bar to the screen's top edge (board 1).
    .frame(height: 760 + Self.riseUnderTabs)
    .frame(maxWidth: .infinity)
    .clipped()
    .overlay {
      LinearGradient(stops: [.init(color: .black.opacity(0.92), location: 0), .init(color: .black.opacity(0.55), location: 0.35),
                             .init(color: .clear, location: 0.7)],
                     startPoint: .leading, endPoint: .trailing)
    }
    .overlay {
      LinearGradient(stops: [.init(color: .clear, location: 0.45), .init(color: Color.KinoPub.background, location: 1)],
                     startPoint: .top, endPoint: .bottom)
    }
    .accessibilityHidden(true)
    .accessibilityIdentifier("main.hero")
  }

  private func text(_ item: ContinueItem) -> some View {
    VStack(alignment: .leading, spacing: 16) {
      Text("Hero_ContinueWatching")
        .font(.callout.weight(.semibold))
        .foregroundStyle(Color.KinoPub.subtitle)
      Text(verbatim: item.displayTitle)
        .font(.system(size: 92, weight: .heavy))
        .foregroundStyle(.white)
        .lineLimit(2)
        .minimumScaleFactor(0.6)
      HStack(spacing: 20) {
        Text(verbatim: item.caption())
          .foregroundStyle(.white.opacity(0.85))
          .lineLimit(1)
        TitleRatingsView(item.displayRatings, style: .caption, size: 24)
      }
      .font(.system(size: 24, weight: .medium))
      if let progress = item.progress, progress > 0 {
        ProgressLine(progress: progress, height: 6)
          .frame(width: 520, height: 6)
          .clipShape(Capsule())
      }
      HStack(spacing: 24) {
        Button { play(item) } label: {
          Label(primaryTitle(item), systemImage: "play.fill")
            .foregroundStyle(.black)
        }
        .buttonStyle(.borderedProminent)
        .tint(.white)
        .focused($focus, equals: .primary)
        .accessibilityIdentifier("main.hero.continue")
        Button {
          navigationState.mainRoutes.append(.detailsById(item.id))
        } label: {
          Text(item.episode == nil ? "Hero_AboutMovie" : "Hero_AboutSeries")
        }
        .buttonStyle(.bordered)
        .focused($focus, equals: .about)
        .accessibilityIdentifier("main.hero.about")
      }
      .focusSection()
      .padding(.top, 12)
      .disabled(isOpening)
    }
    .frame(maxWidth: 900, alignment: .leading)
  }

  private func primaryTitle(_ item: ContinueItem) -> String {
    guard let label = item.episodeLabel else { return String(localized: "Hero_Continue") }
    return "\(String(localized: "Hero_Continue")) \(label)"
  }

  private func play(_ item: ContinueItem) {
    guard let open, !isOpening else { return }
    isOpening = true
    Task {
      await open(item)
      isOpening = false
    }
  }
}
#endif
