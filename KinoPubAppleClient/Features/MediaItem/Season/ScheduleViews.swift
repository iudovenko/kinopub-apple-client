//
//  ScheduleViews.swift
//  KinoPubAppleClient
//
//  What the title page says about new episodes (docs/specs/tvos-1.3.md §17), on every platform: the release line
//  with «Даты: TVmaze» under it, and the episodes still to come at the end of the season (a TV's card, a row
//  elsewhere). Nothing at all without a schedule.
//

import SwiftUI
import KinoPubKit
import KinoPubUI

/// «Новая серия: среда, 30 декабря · С4 · Э11» or «Сериал завершён», then «Даты: TVmaze».
struct TitleReleaseLine: View {
  let model: MediaItemModel
  /// A TV's header: its own sizes and a capsule behind a dated line; nil: the touch screens' text styles.
  var textSize: CGFloat?

  var body: some View {
    if let next = model.nextRelease {
      let episode = ReleaseText.episode(next)
      let boxed = textSize != nil && episode != nil
      VStack(alignment: .leading, spacing: textSize.map { $0 * 0.4 } ?? 3) {
        HStack(spacing: textSize.map { $0 * 0.5 } ?? 6) {
          Image(systemName: episode == nil ? "calendar" : "calendar.badge.clock")
            .accessibilityHidden(true)
          Text(verbatim: ReleaseText.headline(next))
          if let episode {
            Text(verbatim: episode).foregroundStyle(textSize == nil ? Color.KinoPub.subtitle : .white.opacity(0.65))
          }
        }
        .font(textSize.map { .system(size: $0, weight: .semibold) } ?? .subheadline.weight(.semibold))
        .foregroundStyle(episode == nil ? Color.KinoPub.subtitle : Color.KinoPub.text)
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .padding(.horizontal, boxed ? 20 : 0)
        .padding(.vertical, boxed ? 10 : 0)
        .background(.white.opacity(boxed ? 0.16 : 0), in: Capsule())
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("title.release")
        ScheduleSourceText(textSize: textSize.map { $0 * 0.8 })
      }
      .transition(.opacity)
    }
  }
}

/// «Даты: TVmaze», small and grey: TVmaze's terms ask for it wherever its dates show.
struct ScheduleSourceText: View {
  var textSize: CGFloat?

  var body: some View {
    Text("Schedule_Source")
      .font(textSize.map { .system(size: $0) } ?? .caption)
      .foregroundStyle(Color.KinoPub.subtitle)
      .accessibilityIdentifier("title.scheduleSource")
  }
}

/// A TV's card of an episode that has a date but cannot be played yet; takes the focus so the row scrolls to it.
struct UpcomingEpisodeCard: View {
  let airing: EpisodeSchedule.Airing
  @Environment(\.chromeMetrics) private var metrics

  var body: some View {
    Button {} label: {
      VStack(alignment: .leading, spacing: metrics.posterStackSpacing) {
        UpcomingEpisodePicture(airing: airing, dateSize: (metrics.episodeTitleSize ?? 17) * 1.2)
          .clipShape(RoundedRectangle(cornerRadius: metrics.posterCornerRadius, style: .continuous))
          .artworkLift(cornerRadius: metrics.posterCornerRadius)
        VStack(alignment: .leading, spacing: 4) {
          Text(ReleaseText.isOut(airing) ? "Schedule_Soon" : "Schedule_NotOut")
            .font(.system(size: metrics.episodeEyebrowSize ?? 13, weight: .medium))
            .foregroundStyle(Color.KinoPub.subtitle)
          Text(verbatim: String(format: String(localized: "MediaItem_EpisodeNumber"), airing.number))
            .font(.system(size: metrics.episodeTitleSize ?? 15, weight: .semibold))
            .foregroundStyle(Color.KinoPub.text)
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
    }
    .cardButtonStyle()
    .accessibilityElement(children: .combine)
    .accessibilityIdentifier("episode.upcoming")
  }
}

/// The same as a row of the episodes list (iPhone, iPad, Mac): not a button, there is nothing to play.
struct UpcomingEpisodeRow: View {
  let airing: EpisodeSchedule.Airing
  var thumbnailWidth: CGFloat = 112

  var body: some View {
    HStack(alignment: .center, spacing: 12) {
      UpcomingEpisodePicture(airing: airing, dateSize: nil)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .frame(width: thumbnailWidth)
      VStack(alignment: .leading, spacing: 3) {
        Text(verbatim: String(format: String(localized: "MediaItem_EpisodeNumber"), airing.number))
          .font(.subheadline.weight(.semibold))
          .foregroundStyle(Color.KinoPub.text)
        HStack(spacing: 4) {
          Text(verbatim: ReleaseText.short(airing.date) + " ·")
          Text(ReleaseText.isOut(airing) ? "Schedule_Soon" : "Schedule_NotOut")
        }
        .font(.footnote)
        .foregroundStyle(Color.KinoPub.subtitle)
        .lineLimit(1)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
    }
    .padding(8)
    .background(Color.white.opacity(0.03), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    .accessibilityElement(children: .combine)
    .accessibilityIdentifier("episode.upcoming")
  }
}

/// A quiet 16:9 plate with the calendar and, on a TV, the date in big letters.
private struct UpcomingEpisodePicture: View {
  let airing: EpisodeSchedule.Airing
  let dateSize: CGFloat?

  var body: some View {
    LinearGradient(colors: [.white.opacity(0.16), .white.opacity(0.07)], startPoint: .top, endPoint: .bottom)
      .aspectRatio(16.0 / 9.0, contentMode: .fit)
      .overlay {
        VStack(spacing: dateSize.map { $0 * 0.3 } ?? 0) {
          Image(systemName: "calendar")
            .font(dateSize.map { .system(size: $0 * 1.3, weight: .medium) } ?? .title3)
            .foregroundStyle(.white.opacity(0.6))
          if let dateSize {
            Text(verbatim: ReleaseText.short(airing.date))
              .font(.system(size: dateSize, weight: .bold))
              .foregroundStyle(.white)
          }
        }
      }
  }
}
