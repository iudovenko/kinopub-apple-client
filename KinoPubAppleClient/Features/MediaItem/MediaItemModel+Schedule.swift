//
//  MediaItemModel+Schedule.swift
//  KinoPubAppleClient
//
//  New episodes of a show (docs/specs/tvos-1.3.md §17): when the next one airs, the ones still to come and the date
//  of each, from TVmaze. Shown on every platform's title page; nothing is shown without a schedule.
//

import Foundation
import KinoPubBackend
import KinoPubKit

/// The one clock of the dates: fixture runs (`-fixtureFixedDates YES`) stand on a fixed day in a fixed time zone, so
/// «завтра», «Ещё не вышла» and the snapshots do not change from day to day.
enum ScheduleClock {
  /// Monday 28 December 2026, noon in Moscow.
  private static let fixed = Date(timeIntervalSince1970: 1_798_448_400)

  private static var isFixed: Bool {
    #if DEBUG
    UserDefaults.standard.bool(forKey: "fixtureFixedDates")
    #else
    false
    #endif
  }

  static var now: Date { isFixed ? fixed : Date() }

  static var calendar: Calendar {
    var calendar = Calendar.current
    if isFixed, let moscow = TimeZone(identifier: "Europe/Moscow") { calendar.timeZone = moscow }
    return calendar
  }
}

extension MediaItemModel {
  /// The last episode the service has: what comes after it is new.
  private var lastEpisode: (season: Int, number: Int)? {
    orderedEpisodes.last.map { ($0.seasonNumber ?? 1, $0.number) }
  }

  /// nil: a movie, or nothing is known.
  var nextRelease: EpisodeSchedule.Next? {
    guard let schedule, let last = lastEpisode else { return nil }
    return schedule.next(afterSeason: last.season, number: last.number, now: ScheduleClock.now,
                         calendar: ScheduleClock.calendar)
  }

  /// Dated episodes after the last one here (at most 12).
  var upcomingEpisodes: [EpisodeSchedule.Airing] {
    guard let schedule, let last = lastEpisode else { return [] }
    return Array(schedule.upcoming(afterSeason: last.season, number: last.number, now: ScheduleClock.now).prefix(12))
  }

  /// The episodes to come shown at the end of a season's row: its own, and on the last season those of a new one.
  func upcomingEpisodes(inSeason season: Int?) -> [EpisodeSchedule.Airing] {
    guard let season else { return [] }
    let isLast = season == sortedSeasons.last?.number
    return upcomingEpisodes.filter { $0.season == season || (isLast && $0.season > season) }
  }

  func airDate(of episode: Episode) -> Date? {
    schedule?.date(season: episode.seasonNumber ?? 1, number: episode.number)
  }

  /// After the details, on its own: a slow or failing TVmaze never holds the page up, it just shows no dates.
  func loadSchedule() async {
    guard itemLoaded, hasSeasons, schedule == nil else { return }
    #if DEBUG
    // Fixture runs never go to TVmaze: the made-up schedule with `-tvmazeSchedule YES`, otherwise none.
    if UserDefaults.standard.bool(forKey: "seedFixtures") {
      schedule = EpisodeScheduleLoader.isTurnedOn ? DesignFixtures.schedule(id: mediaItemId) : nil
      return
    }
    #endif
    guard let imdb = mediaItem.imdb else { return }
    let loaded = await EpisodeScheduleLoader.shared.schedule(imdb: imdb)
    guard !Task.isCancelled else { return }
    schedule = loaded
  }
}

enum ReleaseText {
  /// «Новая серия: среда, 30 декабря», «Новый сезон: завтра», «Сериал завершён»…
  static func headline(_ next: EpisodeSchedule.Next) -> String {
    switch next {
    case .airs(let airing):
      airing.number == 1 ? String(localized: "Schedule_NewSeason \(day(airing.date))")
        : String(localized: "Schedule_NewEpisode \(day(airing.date))")
    case .awaited(let airing): String(localized: "Schedule_Awaited \(short(airing.date))")
    case .unknown: String(localized: "Schedule_Unknown")
    case .ended: String(localized: "Schedule_Ended")
    }
  }

  /// «С4 · Э11» of the episode the headline is about.
  static func episode(_ next: EpisodeSchedule.Next) -> String? {
    switch next {
    case .airs(let airing), .awaited(let airing): EpisodeLabel.short(season: airing.season, episode: airing.number)
    case .unknown, .ended: nil
    }
  }

  /// «сегодня», «завтра», else «среда, 30 декабря» (with the year when it is another one), by `ScheduleClock`.
  static func day(_ date: Date) -> String {
    let calendar = ScheduleClock.calendar
    let now = ScheduleClock.now
    if calendar.isDate(date, inSameDayAs: now) { return String(localized: "Schedule_Today") }
    if let tomorrow = calendar.date(byAdding: .day, value: 1, to: now), calendar.isDate(date, inSameDayAs: tomorrow) {
      return String(localized: "Schedule_Tomorrow")
    }
    let format = style(Date.FormatStyle.dateTime.weekday(.wide).day().month(.wide), calendar: calendar)
    return date.formatted(calendar.isDate(date, equalTo: now, toGranularity: .year) ? format : format.year())
  }

  /// «30 дек.», with the year when it is another one.
  static func short(_ date: Date) -> String {
    let calendar = ScheduleClock.calendar
    let format = style(Date.FormatStyle.dateTime.day().month(.abbreviated), calendar: calendar)
    return date.formatted(calendar.isDate(date, equalTo: ScheduleClock.now, toGranularity: .year) ? format : format.year())
  }

  /// Not out yet (the date is still to come) or out elsewhere and coming soon.
  static func isOut(_ airing: EpisodeSchedule.Airing) -> Bool { airing.date <= ScheduleClock.now }

  private static func style(_ base: Date.FormatStyle, calendar: Calendar) -> Date.FormatStyle {
    var style = base
    style.calendar = calendar
    style.timeZone = calendar.timeZone
    return style
  }
}
