//
//  EpisodeSchedule.swift
//  KinoPubKit
//
//  When the episodes of a show air (docs/specs/tvos-1.3.md §17). kino.pub does not say, so the dates come from TVmaze
//  (open, no key), found by the show's IMDb number; nothing about the user is sent. A switch in «Просмотр» turns the
//  requests themselves off.
//

import Foundation

public struct EpisodeSchedule: Equatable, Sendable {
  public struct Airing: Equatable, Sendable, Identifiable {
    public let season: Int
    public let number: Int
    public let date: Date
    public var id: String { "airing.\(season).\(number)" }

    public init(season: Int, number: Int, date: Date) {
      self.season = season
      self.number = number
      self.date = date
    }

    func isAfter(season other: Int, number otherNumber: Int) -> Bool {
      (season, number) > (other, otherNumber)
    }
  }

  /// What to tell about new episodes.
  public enum Next: Equatable, Sendable {
    /// Airs today or later.
    case airs(Airing)
    /// Has aired, but the service does not have it yet.
    case awaited(Airing)
    /// The show goes on, no date is announced.
    case unknown
    case ended
  }

  /// In order, dated ones only.
  public let airings: [Airing]
  public let hasEnded: Bool

  /// An aired episode the service still lacks after this long is not coming: the numbering differs.
  private static let longestDelay: TimeInterval = 45 * 24 * 3600

  public init(airings: [Airing], hasEnded: Bool) {
    self.airings = airings.sorted { ($0.season, $0.number) < ($1.season, $1.number) }
    self.hasEnded = hasEnded
  }

  /// Episodes after the last one the service has: those to come and those just aired.
  public func upcoming(afterSeason season: Int, number: Int, now: Date = Date()) -> [Airing] {
    airings.filter { $0.isAfter(season: season, number: number) && now.timeIntervalSince($0.date) < Self.longestDelay }
  }

  public func next(afterSeason season: Int, number: Int, now: Date = Date(), calendar: Calendar = .current) -> Next {
    guard let first = upcoming(afterSeason: season, number: number, now: now).first else { return hasEnded ? .ended : .unknown }
    return first.date >= calendar.startOfDay(for: now) ? .airs(first) : .awaited(first)
  }

  public func date(season: Int, number: Int) -> Date? {
    airings.first { $0.season == season && $0.number == number }?.date
  }
}

/// Loads schedules and keeps them for a few hours, in memory only.
public actor EpisodeScheduleLoader {
  /// The app's loader: on unless the person turned the dates off in «Просмотр» (on when never set).
  public static let shared = EpisodeScheduleLoader(isEnabled: { EpisodeScheduleLoader.isTurnedOn })

  /// The switch in «Просмотр».
  public static let enabledKey = "schedule.tvmaze"

  /// What the switch says; on while it was never touched (`bool(forKey:)` would read an unset key as off).
  public static var isTurnedOn: Bool { UserDefaults.standard.object(forKey: enabledKey) as? Bool ?? true }

  private static let lifetime: TimeInterval = 6 * 3600
  private let session: URLSession
  private let isEnabled: @Sendable () -> Bool
  private var cache: [Int: (schedule: EpisodeSchedule, at: Date)] = [:]

  public init(session: URLSession = EpisodeScheduleLoader.makeSession(), isEnabled: @escaping @Sendable () -> Bool) {
    self.session = session
    self.isEnabled = isEnabled
  }

  /// nil: turned off, no such show, or the site did not answer. The page then simply says nothing about dates.
  public func schedule(imdb: Int) async -> EpisodeSchedule? {
    guard isEnabled(), imdb > 0 else { return nil }
    if let ready = cache[imdb], Date().timeIntervalSince(ready.at) < Self.lifetime { return ready.schedule }
    guard let lookup = URL(string: "https://api.tvmaze.com/lookup/shows?imdb=tt" + String(format: "%07d", imdb)),
          let show: ShowID = await load(lookup),
          let page = URL(string: "https://api.tvmaze.com/shows/\(show.id)?embed=episodes"),
          let data = await data(page), let schedule = Self.parse(data) else { return nil }
    // Turned off while it was loading: nothing is kept.
    guard isEnabled() else { return nil }
    cache[imdb] = (schedule, Date())
    return schedule
  }

  /// Forgets every schedule (the switch was turned off).
  public func clear() {
    cache = [:]
  }

  /// Ephemeral, and with a plain client name: the site learns nothing of the app or its user.
  public static func makeSession(configuration: URLSessionConfiguration = .ephemeral) -> URLSession {
    configuration.timeoutIntervalForRequest = 12
    configuration.httpAdditionalHeaders = ["User-Agent": "tv-schedule"]
    return URLSession(configuration: configuration)
  }

  static func parse(_ data: Data) -> EpisodeSchedule? {
    guard let show = try? JSONDecoder().decode(Show.self, from: data) else { return nil }
    let airings = (show.embedded?.episodes ?? []).compactMap { episode -> EpisodeSchedule.Airing? in
      guard let number = episode.number, let date = episode.airstamp.flatMap({ try? Date($0, strategy: .iso8601) }) else { return nil }
      return EpisodeSchedule.Airing(season: episode.season, number: number, date: date)
    }
    return EpisodeSchedule(airings: airings, hasEnded: show.status == "Ended")
  }

  private func load<Value: Decodable>(_ url: URL) async -> Value? {
    guard let data = await data(url) else { return nil }
    return try? JSONDecoder().decode(Value.self, from: data)
  }

  private func data(_ url: URL) async -> Data? {
    guard let (data, response) = try? await session.data(from: url),
          (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
    return data
  }

  private struct ShowID: Decodable { let id: Int }

  private struct Show: Decodable {
    let status: String?
    let embedded: Embedded?

    struct Embedded: Decodable { let episodes: [Entry]? }
    struct Entry: Decodable {
      let season: Int
      let number: Int?
      let airstamp: String?
    }

    enum CodingKeys: String, CodingKey {
      case status
      case embedded = "_embedded"
    }
  }
}
