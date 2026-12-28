//
//  ContinueCard.swift
//  KinoPubAppleClient
//

import SwiftUI
import KinoPubUI
import KinoPubBackend

/// The frame fills the card; the title and where you are sit on a dark scrim at the bottom, the progress line runs
/// along the bottom edge. Tap plays; «…» (and a long press) offers another episode or hiding the card.
/// Home's «Продолжить» shelf and, on a TV, the «Все ›» wall of it show the same card.
struct ContinueCard: View {
  static let cornerRadius: CGFloat = 18

  let item: ContinueItem
  let model: ContinueWatchingModel
  var hero = false
  var compactCaption = false
  var fullCaption = false
  var maxScores = 2
  let onOpen: (ContinueItem) async -> Void

  @Environment(\.screenInset) private var screenInset
  @Environment(\.chromeMetrics) private var metrics

  private var cornerRadius: CGFloat { Self.cornerRadius }

  var body: some View {
    Button { Task { await model.opening(item, onOpen) } } label: {
      Color.KinoPub.skeleton
        .aspectRatio(16.0 / 9.0, contentMode: .fit)
        .overlay {
          CachedImage(url: URL(string: item.entry.media?.thumbnail ?? item.entry.item.posters?.wide ?? item.entry.item.posters?.medium ?? "")) { phase in
            if case .success(let image) = phase {
              image.resizable().scaledToFill()
            } else {
              Image(systemName: "play.rectangle").font(.title).foregroundStyle(.secondary)
            }
          }
        }
        .overlay(alignment: .bottom) {
          // Keeps the caption readable over bright frames.
          // The big card's scrim starts higher: in portrait the scores sit beside the title, over the artwork.
          LinearGradient(stops: [.init(color: .clear, location: hero ? 0.4 : 0.5),
                                 .init(color: .black.opacity(0.75), location: hero ? 0.78 : 0.85),
                                 .init(color: .black.opacity(0.86), location: 1)],
                         startPoint: .top, endPoint: .bottom)
        }
        .overlay(alignment: .bottomLeading) {
          // The title has the whole width; «Смотреть» sits on the line of where you are, not beside the title.
          Group {
            if hero {
              // The big card: where you are and the scores on one line; when they do not fit beside «Смотреть»
              // (portrait), the scores move up beside the title, where there is room.
              ViewThatFits(in: .horizontal) {
                if fullCaption { captionBlock(item, hero: true, compactCaption: compactCaption, caption: subtitle(item, spoken: true), scores: .belowFixed) }
                captionBlock(item, hero: true, compactCaption: compactCaption, caption: subtitle(item), scores: .belowFixed)
                captionBlock(item, hero: true, compactCaption: compactCaption, caption: subtitle(item), scores: .besideTitle)
                captionBlock(item, hero: true, compactCaption: compactCaption, caption: subtitle(item), scores: .none)
              }
            } else {
              captionBlock(item, hero: false, compactCaption: compactCaption, caption: nil,
                           scores: .below(full: fullCaption, maxScores: maxScores))
            }
          }
          .padding(.horizontal, compactCaption ? 12 : metrics.continueCaptionInset)
          .padding(.bottom, compactCaption ? 16 : 24)
        }
        .overlay {
          if model.openingId == item.id {
            ProgressView().tint(.white).controlSize(.large)
          }
        }
        .overlay(alignment: .bottom) {
          if let progress = item.progress, progress > 0 {
            ProgressLine(progress: progress, height: compactCaption ? 3 : 4)
              .clipShape(Capsule())
              .padding(.horizontal, compactCaption ? 12 : metrics.continueCaptionInset)
              .padding(.bottom, compactCaption ? 8 : 12)
          }
        }
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: cornerRadius, style: .continuous).strokeBorder(.white.opacity(0.08)) }
        .contentShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        // A TV lifts the frame itself, as a poster, instead of putting it on a light platter.
        .artworkLift(cornerRadius: cornerRadius)
        .reportsShelfFocus()
        .showsArtInFocus(URL(string: item.entry.media?.thumbnail ?? item.entry.item.posters?.wide ?? item.entry.item.posters?.medium ?? ""))
    }
    .cardButtonStyle()
    .modifier(ContinueCardAccessibility(label: [title(item), subtitle(item, spoken: true), item.displayRatings.spokenText()]
                                          .compactMap { $0 }.joined(separator: ", "),
                                        progress: item.progress,
                                        menu: item.titleMenu(hide: { model.hide(item) })))
    // Outside the card's button, so a tap on it opens the menu instead of playing.
    .overlay(alignment: .topTrailing) {
      moreMenu(item)
        .padding(4)
    }
  }

  private func moreMenu(_ item: ContinueItem) -> some View {
    TitleActionsMenu(item.titleMenu(hide: { model.hide(item) })) {
      Image(systemName: "ellipsis")
        .font(.subheadline.weight(.bold))
        .foregroundStyle(.white)
        .frame(width: 32, height: 32)
        .glassEffect(.regular.tint(.black.opacity(0.25)), in: Circle())
        .frame(width: 44, height: 44)
        .contentShape(Circle())
    }
    .menuStyle(.button)
    .buttonStyle(.plain)
    .accessibilityLabel(Text("Continue_More"))
    .accessibilityIdentifier("continueWatching.more")
    .duplicatesLongPressMenu()
  }

  private func title(_ item: ContinueItem) -> String { item.displayTitle }
  private func subtitle(_ item: ContinueItem, spoken: Bool = false) -> String { item.caption(spoken: spoken) }

  private enum ScoresPlace {
    /// On the caption line, the caption whole (the big card tries this first).
    case belowFixed
    /// Beside the title (the big card in portrait).
    case besideTitle
    /// The small cards: `ContinueCaptionLine` picks what fits.
    case below(full: Bool, maxScores: Int)
    case none
  }

  /// Title over «where you are» (and «Смотреть» on the big card), with the scores where `scores` says.
  private func captionBlock(_ item: ContinueItem, hero: Bool, compactCaption: Bool, caption: String?,
                            scores: ScoresPlace) -> some View {
    let size: CGFloat = compactCaption ? 12 : metrics.continueCaptionSize
    let ratings = item.displayRatings
    let fixed: Bool = { if case .belowFixed = scores { return true }; if case .besideTitle = scores { return true }; return false }()
    return VStack(alignment: .leading, spacing: 3) {
      HStack(alignment: .firstTextBaseline, spacing: 10) {
        Text(title(item))
          .font(hero ? .system(size: 22, weight: .heavy)
                : (compactCaption ? .system(size: 15, weight: .bold)
                   : metrics.continueTitleSize.map { .system(size: $0, weight: .bold) } ?? .headline))
          .foregroundStyle(.white)
          .lineLimit(1)
          .fixedSize(horizontal: fixed, vertical: false)
        if case .besideTitle = scores, !ratings.isEmpty {
          // Over the artwork: a size up and the title's shadow, so «КП» does not sink into a bright frame.
          TitleRatingsView(ratings, style: .caption, size: size + 1)
            .shadow(color: .black.opacity(0.5), radius: 3, y: 1)
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      HStack(alignment: .center, spacing: 12) {
        Group {
          switch scores {
          case .below(let full, let maxScores):
            ContinueCaptionLine(full: full ? subtitle(item, spoken: true) : nil, short: subtitle(item),
                                ratings: ratings, size: size, spacing: compactCaption ? 8 : 10, maxScores: maxScores)
          case .belowFixed:
            HStack(spacing: 10) {
              ContinueCaptionLine.caption(caption ?? "", size: size).fixedSize(horizontal: true, vertical: false)
              if !ratings.isEmpty { TitleRatingsView(ratings, style: .caption, size: size) }
            }
          case .besideTitle:
            ContinueCaptionLine.caption(caption ?? "", size: size).fixedSize(horizontal: true, vertical: false)
          case .none:
            ContinueCaptionLine.caption(caption ?? "", size: size)
          }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        if hero {
          // Drawn only: the whole card is the button.
          HStack(spacing: 7) {
            Image(systemName: "play.fill").font(.system(size: 12))
            Text("Continue_Watch")
          }
          .font(.system(size: 15, weight: .bold))
          .foregroundStyle(.black)
          .padding(.horizontal, screenInset)
          .frame(height: 38)
          .background(Color.white, in: Capsule())
          .fixedSize()
          .accessibilityHidden(true)
        }
      }
    }
  }
}

/// «Сезон 2, серия 4 · осталось 24 мин   КП 8,0  IMDb 8,7» on a card: the first that fits of the full caption with
/// the scores, the short one with the scores, the short one with Kinopoisk only, the short one cut. Where you are
/// is never cut for a score.
private struct ContinueCaptionLine: View {
  let full: String?
  let short: String
  let ratings: TitleRatings
  let size: CGFloat
  let spacing: CGFloat
  /// 2: both scores, 1: Kinopoisk (else IMDb) only, 0: none; the same for every card of a grid.
  var maxScores: Int = 2

  var body: some View {
    let shown = maxScores >= 2 ? ratings : (maxScores == 1 ? ratings.primaryOnly ?? ratings : TitleRatings(kinopoisk: nil, imdb: nil))
    ViewThatFits(in: .horizontal) {
      if let full { line(full, shown) }
      line(short, shown)
      if shown.scores.count > 1, let primary = shown.primaryOnly { line(short, primary) }
      Self.caption(short, size: size)
    }
  }

  static func caption(_ text: String, size: CGFloat) -> some View {
    Text(verbatim: text)
      .lineLimit(1)
      .font(.system(size: size))
      .foregroundStyle(.white.opacity(0.85))
  }

  private func line(_ text: String, _ ratings: TitleRatings) -> some View {
    HStack(spacing: spacing) {
      Self.caption(text, size: size).fixedSize(horizontal: true, vertical: false)
      if !ratings.isEmpty { TitleRatingsView(ratings, style: .caption, size: size) }
    }
  }
}

/// What VoiceOver and the tests see on every «Продолжить» entry (big card, row or phone card): one element named
/// `continueWatching.card` with the title and where you are, the progress as its value, and the «…» actions.
private struct ContinueCardAccessibility: ViewModifier {
  let label: String
  let progress: Double?
  let menu: TitleMenu

  func body(content: Content) -> some View {
    content
      .accessibilityElement(children: .ignore)
      .accessibilityIdentifier("continueWatching.card")
      .accessibilityLabel(Text(verbatim: label))
      .accessibilityValue(progress.map { Text($0.formatted(.percent.precision(.fractionLength(0)))) } ?? Text(verbatim: ""))
      .titleActions(menu)
  }
}
