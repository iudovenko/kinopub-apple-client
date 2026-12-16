//
//  RandomEpisodePicker.swift
//  KinoPubKit
//
//  «Случайная серия»: any released episode of the show, but not one of the last few picks, so pressing the button
//  again does not land on what was just shown.
//

import Foundation

public struct RandomEpisodePicker {
  /// How many recent picks are left out (fewer when the show is short).
  public static let memory = 10

  private let defaults: UserDefaults

  public init(defaults: UserDefaults = .standard) {
    self.defaults = defaults
  }

  /// Picks one of `candidates` (episode ids) avoiding the recent picks for `showId`, and remembers it.
  public func pick<ID: Hashable & Codable>(from candidates: [ID], showId: Int,
                                           using generator: inout some RandomNumberGenerator) -> ID? {
    guard !candidates.isEmpty else { return nil }
    let recent = recentPicks(showId: showId, as: ID.self)
    // Always leave at least one candidate: a short show cycles through all of its episodes.
    let avoided = Set(recent.suffix(min(Self.memory, candidates.count - 1)))
    let pool = candidates.filter { !avoided.contains($0) }
    guard let choice = (pool.isEmpty ? candidates : pool).randomElement(using: &generator) else { return nil }
    remember(choice, showId: showId, recent: recent)
    return choice
  }

  public func pick<ID: Hashable & Codable>(from candidates: [ID], showId: Int) -> ID? {
    var generator = SystemRandomNumberGenerator()
    return pick(from: candidates, showId: showId, using: &generator)
  }

  private func key(_ showId: Int) -> String { "randomEpisode.recent.\(showId)" }

  private func recentPicks<ID: Codable>(showId: Int, as: ID.Type) -> [ID] {
    guard let data = defaults.data(forKey: key(showId)) else { return [] }
    return (try? JSONDecoder().decode([ID].self, from: data)) ?? []
  }

  private func remember<ID: Codable>(_ id: ID, showId: Int, recent: [ID]) {
    let updated = Array((recent + [id]).suffix(Self.memory))
    if let data = try? JSONEncoder().encode(updated) { defaults.set(data, forKey: key(showId)) }
  }
}
