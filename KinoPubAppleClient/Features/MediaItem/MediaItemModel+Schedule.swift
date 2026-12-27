//
//  MediaItemModel+Schedule.swift
//  KinoPubAppleClient
//

import Foundation
import KinoPubBackend
import KinoPubKit

/// New episodes of a show: when the next one airs and what is still to come.
extension MediaItemModel {
  /// nil: a movie, or nothing is known.
  var nextRelease: EpisodeSchedule.Next? {
    guard let schedule, let last = orderedEpisodes.last else { return nil }
    return schedule.next(afterSeason: last.seasonNumber ?? 1, number: last.number)
  }

  var upcomingEpisodes: [EpisodeSchedule.Airing] {
    guard let schedule, let last = orderedEpisodes.last else { return [] }
    return Array(schedule.upcoming(afterSeason: last.seasonNumber ?? 1, number: last.number).prefix(12))
  }

  func airDate(of episode: Episode) -> Date? {
    schedule?.date(season: episode.seasonNumber ?? 1, number: episode.number)
  }

  func loadSchedule() async {
    guard itemLoaded, hasSeasons, schedule == nil, let imdb = mediaItem.imdb else { return }
    schedule = await EpisodeScheduleLoader.shared.schedule(imdb: imdb)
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

  static func episode(_ next: EpisodeSchedule.Next) -> String? {
    switch next {
    case .airs(let airing), .awaited(let airing): EpisodeLabel.short(season: airing.season, episode: airing.number)
    case .unknown, .ended: nil
    }
  }

  /// «сегодня», «завтра», else «среда, 30 декабря» (with the year when it is another one).
  static func day(_ date: Date) -> String {
    let calendar = Calendar.current
    if calendar.isDateInToday(date) || calendar.isDateInTomorrow(date) {
      let formatter = DateFormatter()
      formatter.dateStyle = .medium
      formatter.timeStyle = .none
      formatter.doesRelativeDateFormatting = true
      return formatter.string(from: date).lowercased()
    }
    let format = Date.FormatStyle.dateTime.weekday(.wide).day().month(.wide)
    return date.formatted(calendar.isDate(date, equalTo: .now, toGranularity: .year) ? format : format.year())
  }

  /// «30 дек.», with the year when it is another one.
  static func short(_ date: Date) -> String {
    let format = Date.FormatStyle.dateTime.day().month(.abbreviated)
    return date.formatted(Calendar.current.isDate(date, equalTo: .now, toGranularity: .year) ? format : format.year())
  }
}
