//
//  ProfileSettings.swift
//  KinoPubUI
//
//  Pure logic behind the profile screen: subscription period and the default download quality setting.
//

import Foundation

/// "62 days left · until 15 February 2027" computed from the fractional number of days the API reports.
public struct SubscriptionPeriod: Equatable, Sendable {
  /// Whole days left (rounded down; 0 on the last day).
  public let daysLeft: Int
  /// Moment the subscription ends: now + the exact (fractional) number of days.
  public let endDate: Date

  public init(daysLeft: Int, endDate: Date) {
    self.daysLeft = daysLeft
    self.endDate = endDate
  }

  /// `nil` when the subscription is inactive or already over.
  public init?(days: Double, isActive: Bool = true, now: Date = Date()) {
    guard isActive, days.isFinite, days > 0 else { return nil }
    self.init(daysLeft: Int(days.rounded(.down)), endDate: now.addingTimeInterval(days * 86_400))
  }

  /// "15 февраля 2027 г." / "15 February 2027".
  public func formattedEndDate(locale: Locale = .current, calendar: Calendar = .current) -> String {
    let formatter = DateFormatter()
    formatter.locale = locale
    formatter.calendar = calendar
    formatter.timeZone = calendar.timeZone
    formatter.setLocalizedDateFormatFromTemplate("dMMMMy")
    return formatter.string(from: endDate)
  }
}

/// Preferred download quality (vertical resolution), stored in UserDefaults by the profile settings.
public enum DownloadQualityPreference {
  /// UserDefaults key; the value is an `Int` height (e.g. 1080). Missing means `fallbackHeight`.
  public static let defaultsKey = "downloads.defaultQuality"
  /// Matches the download sheet's historical default.
  public static let fallbackHeight = 720
  /// Heights offered in the picker, best first.
  public static let options = [2160, 1080, 720, 480]

  /// The stored height, or `fallbackHeight` when nothing valid is stored.
  public static func storedHeight(in defaults: UserDefaults = .standard) -> Int {
    let value = defaults.integer(forKey: defaultsKey)
    return options.contains(value) ? value : fallbackHeight
  }

  /// The available height closest to the preferred one (ties go to the lower, smaller file).
  public static func closest(to preferred: Int, in available: [Int]) -> Int? {
    available.min { lhs, rhs in
      let left = abs(lhs - preferred), right = abs(rhs - preferred)
      return left == right ? lhs < rhs : left < right
    }
  }

  /// "4K" for 2160, otherwise "1080p".
  public static func label(for height: Int) -> String {
    height >= 2160 ? "4K" : "\(height)p"
  }
}
