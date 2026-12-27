//
//  EpisodesRail.swift
//  KinoPubAppleClient
//
//  A TV's episodes: every season in one row of cards, as in the Apple TV app. The season tabs follow the focused card,
//  and a focused tab brings its season. Coming into the row lands on the episode to watch next, or on the one left.
//

import SwiftUI
import KinoPubUI
import KinoPubBackend
import KinoPubKit

struct EpisodesRail<Tools: View, Card: View>: View {
  @Bindable var model: MediaItemModel
  let inset: CGFloat
  let cardWidth: CGFloat
  /// Right of the tabs: what is watched, «Случайная серия», the season's menu.
  @ViewBuilder let tools: Tools
  @ViewBuilder let card: (Episode) -> Card

  @Environment(\.chromeMetrics) private var metrics
  @FocusState private var episodeFocus: String?
  @FocusState private var tabFocus: Int?
  /// Where the row takes the focus.
  @State private var landing: String?
  @State private var position = ScrollPosition(idType: String.self)
  private static var top: String { "episodesRail.top" }

  var body: some View {
    ScrollViewReader { page in
      VStack(alignment: .leading, spacing: 6) {
        HStack(alignment: .center, spacing: 24) {
          tabs
          Spacer(minLength: 12)
          tools
        }
        .padding(.horizontal, inset)
        .focusGroup()
        .id(Self.top)
        row
      }
      .onChange(of: episodeFocus != nil || tabFocus != nil) { _, inside in
        guard inside else { return }
        withAnimation(.smooth(duration: 0.5)) { page.scrollTo(Self.top, anchor: UnitPoint(x: 0.5, y: 0.1)) }
      }
    }
    .onAppear {
      guard landing == nil, let start = target(of: model.selectedSeason) else { return }
      landing = start
      position.scrollTo(id: start, anchor: .leading)
    }
  }

  // MARK: - Seasons

  private var tabs: some View {
    ScrollViewReader { proxy in
      ScrollView(.horizontal) {
        HStack(spacing: 8) {
          ForEach(model.sortedSeasons) { season in
            let isSelected = season.number == model.selectedSeason
            Button { show(season.number) } label: {
              HStack(spacing: 10) {
                Text("MediaItem_Season \(season.number)")
                if model.isSeasonWatched(season) {
                  Image(systemName: "checkmark").font(.system(size: 18, weight: .bold)).accessibilityHidden(true)
                }
              }
            }
            .buttonStyle(SeasonTabStyle(isSelected: isSelected))
            .focused($tabFocus, equals: season.number)
            .accessibilityAddTraits(isSelected ? .isSelected : [])
            .accessibilityIdentifier("mediaItem.seasonTab")
            .id(season.number)
          }
        }
        .padding(.vertical, 8)
        // Room for the focused tab at the edges, where the row is cut.
        .padding(.horizontal, 16)
      }
      .scrollIndicators(.never)
      .shelfScrollClip()
      .padding(.horizontal, -16)
      .onChange(of: model.selectedSeason, initial: true) { _, number in
        withAnimation(.smooth) { proxy.scrollTo(number, anchor: .center) }
      }
    }
    .onChange(of: tabFocus) { old, new in
      guard let new, new != model.selectedSeason else { return }
      // From the cards the nearest tab gets the focus: it belongs on the season shown.
      if old == nil { tabFocus = model.selectedSeason } else { show(new) }
    }
  }

  private func show(_ season: Int) {
    guard let start = target(of: season) else { return }
    landing = start
    withAnimation(.smooth(duration: 0.5)) {
      model.selectedSeason = season
      position.scrollTo(id: start, anchor: .leading)
    }
  }

  /// The season's episode to continue, else its first.
  private func target(of season: Int) -> String? {
    if let next = model.upNext, next.seasonNumber == season { return Self.id(next) }
    return model.orderedEpisodes.first { $0.seasonNumber == season }.map(Self.id)
  }

  // MARK: - Cards

  private var row: some View {
    ScrollView(.horizontal) {
      LazyHStack(alignment: .top, spacing: metrics.cardSpacing) {
        ForEach(model.orderedEpisodes) { episode in
          card(episode)
            .frame(width: cardWidth)
            .focused($episodeFocus, equals: Self.id(episode))
            .id(Self.id(episode))
        }
        ForEach(model.upcomingEpisodes) { airing in
          UpcomingEpisodeCard(airing: airing)
            .frame(width: cardWidth)
            .focused($episodeFocus, equals: airing.id)
            .id(airing.id)
        }
      }
      .scrollTargetLayout()
      .padding(.vertical, metrics.cardFocusRoom)
    }
    .contentMargins(.horizontal, inset, for: .scrollContent)
    .scrollPosition($position, anchor: .leading)
    .scrollIndicators(.never)
    .shelfScrollClip()
    .onChange(of: episodeFocus) { old, new in
      guard let new else { return }
      if old == nil, let landing, landing != new {
        episodeFocus = landing
        return
      }
      landing = new
      if let season = season(of: new), season != model.selectedSeason {
        withAnimation(.smooth) { model.selectedSeason = season }
      }
    }
  }

  private static func id(_ episode: Episode) -> String { "episode.\(episode.id)" }

  private func season(of id: String) -> Int? {
    model.orderedEpisodes.first { Self.id($0) == id }?.seasonNumber
  }
}

/// The shown season white, the others quiet; the focused one a white capsule with dark text.
private struct SeasonTabStyle: ButtonStyle {
  let isSelected: Bool

  func makeBody(configuration: ButtonStyleConfiguration) -> some View {
    Tab(label: configuration.label, isSelected: isSelected)
  }

  private struct Tab: View {
    let label: ButtonStyleConfiguration.Label
    let isSelected: Bool
    @Environment(\.isFocused) private var isFocused

    var body: some View {
      label
        .font(.system(size: 29, weight: isSelected ? .bold : .semibold))
        .foregroundStyle(isFocused ? Color.black : Color.white.opacity(isSelected ? 1 : 0.55))
        .padding(.horizontal, 26)
        .frame(height: 60)
        .background(Color.white.opacity(isFocused ? 1 : (isSelected ? 0.16 : 0)), in: Capsule())
        .scaleEffect(isFocused ? 1.05 : 1)
        .animation(.easeOut(duration: 0.15), value: isFocused)
    }
  }
}

/// An episode that has a date but cannot be played yet; takes the focus so the row scrolls to it.
private struct UpcomingEpisodeCard: View {
  let airing: EpisodeSchedule.Airing
  @Environment(\.chromeMetrics) private var metrics

  var body: some View {
    Button {} label: {
      VStack(alignment: .leading, spacing: metrics.posterStackSpacing) {
        LinearGradient(colors: [.white.opacity(0.16), .white.opacity(0.07)], startPoint: .top, endPoint: .bottom)
          .aspectRatio(16.0 / 9.0, contentMode: .fit)
          .overlay {
            VStack(spacing: 12) {
              Image(systemName: "calendar").font(.system(size: 44, weight: .medium)).foregroundStyle(.white.opacity(0.6))
              Text(verbatim: ReleaseText.short(airing.date)).font(.system(size: 34, weight: .bold)).foregroundStyle(.white)
            }
          }
          .clipShape(RoundedRectangle(cornerRadius: metrics.posterCornerRadius, style: .continuous))
          .artworkLift(cornerRadius: metrics.posterCornerRadius)
        VStack(alignment: .leading, spacing: 4) {
          Text(verbatim: String(format: String(localized: "MediaItem_EpisodeNumber"), airing.number))
            .font(.system(size: 26, weight: .semibold))
            .foregroundStyle(.white)
          Text(airing.date > .now ? "Schedule_NotOut" : "Schedule_Soon")
            .font(.system(size: 20, weight: .medium))
            .foregroundStyle(Color.KinoPub.subtitle)
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
    }
    .cardButtonStyle()
    .accessibilityElement(children: .combine)
    .accessibilityIdentifier("episode.upcoming")
  }
}
