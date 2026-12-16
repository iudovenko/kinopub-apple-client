//
//  String+Localization.swift
//  KinoPubAppleClient
//
//  Created by Kirill Kunst on 2.08.2023.
//

import Foundation

extension String {
  var localized: String {
    NSLocalizedString(self, comment: "")
  }
}

/// The one format for "season / episode" captions (Continue watching, title page button, Downloads, History):
/// a short visible form and a spelled-out one for VoiceOver.
enum EpisodeLabel {
  /// "S1 · E6" / "С1 · Э6".
  static func short(season: Int, episode: Int) -> String {
    String(localized: "Episode_Short \(season) \(episode)")
  }

  /// "Season 1, episode 6" / "Сезон 1, серия 6": VoiceOver, and on screen wherever there is room
  /// (the player, History, the title page caption).
  static func full(season: Int, episode: Int) -> String {
    String(localized: "Episode_Full \(season) \(episode)")
  }

  /// "season 1, episode 6" / "сезон 1, серия 6", inside a phrase: «Продолжить сезон 1, серия 6».
  static func inline(season: Int, episode: Int) -> String {
    String(localized: "Episode_Inline \(season) \(episode)")
  }
}
