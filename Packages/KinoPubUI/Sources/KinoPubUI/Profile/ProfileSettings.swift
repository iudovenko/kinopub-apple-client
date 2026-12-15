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

/// Preferred streaming quality, chosen in the profile (and remembered from the player's quality menu).
/// `0` is automatic: the device and network decide, as before.
public enum StreamQualityPreference {
  /// UserDefaults key; the value is an `Int` height (0 = automatic).
  public static let defaultsKey = "player.streamQuality"
  public static let automatic = 0
  /// Offered in the profile, automatic first.
  public static let options = [automatic, 2160, 1080, 720]

  public static func storedHeight(in defaults: UserDefaults = .standard) -> Int {
    let value = defaults.integer(forKey: defaultsKey)
    return options.contains(value) ? value : automatic
  }

  /// Remembers a quality picked in the player (`nil` = automatic); labels it cannot read are ignored.
  public static func save(label: String?, to defaults: UserDefaults = .standard) {
    guard let label else { defaults.set(automatic, forKey: defaultsKey); return }
    guard let height = height(of: label) else { return }
    defaults.set(options.filter { $0 != automatic }.min { abs($0 - height) < abs($1 - height) } ?? automatic, forKey: defaultsKey)
  }

  /// The vertical resolution in a stream label: "1080p" → 1080, "4K" / "2160p" → 2160.
  public static func height(of label: String) -> Int? {
    let text = label.lowercased().trimmingCharacters(in: .whitespaces)
    if text == "4k" || text == "uhd" { return 2160 }
    return Int(text.filter(\.isNumber))
  }

  /// The stream to start with: the best one not above the preferred height, else the smallest offered.
  /// `nil` for automatic, or when no label can be read.
  public static func pick(preferred: Int, from labels: [String]) -> String? {
    guard preferred != automatic else { return nil }
    let known = labels.compactMap { label in height(of: label).map { (label, $0) } }
    let fitting = known.filter { $0.1 <= preferred }
    return (fitting.max { $0.1 < $1.1 } ?? known.min { $0.1 < $1.1 })?.0
  }
}
