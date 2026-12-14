//
//  DiscoverFeed.swift
//  KinoPubBackend
//

import Foundation

public enum DiscoverFeed {
  /// The year for «Лучшее за год»: in the first weeks the new year has too few releases to rank.
  public static func topYear(for date: Date, calendar: Calendar = .current) -> Int {
    let c = calendar.dateComponents([.year, .month], from: date)
    let year = c.year ?? 2025
    return (c.month ?? 1) <= 2 ? year - 1 : year
  }
}
