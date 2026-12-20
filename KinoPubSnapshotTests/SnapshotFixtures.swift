//
//  SnapshotFixtures.swift
//  KinoPubSnapshotTests
//
//  Titles for component snapshots: the same CDN-shaped URLs as the app's design fixtures, so the host's
//  `-fixtureImages` answers them with generated posters.
//

import KinoPubBackend

enum SnapshotFixtures {

  static func item(_ id: Int, _ title: String, type: String = "movie", kinopoisk: Double? = 7.9, imdb: Double? = 8.3,
                   quality: Int = 1080, year: Int = 2024) -> MediaItem {
    MediaItem.fixture(id: id, title: title, year: year, type: type,
                      poster: "https://m.staticpop.net/poster/item/big/\(id).jpg", imdb: imdb, views: 1_000,
                      plot: "Действие разворачивается в мире, где существуют супергерои.",
                      wide: "https://m.staticpop.net/poster/item/wide/\(id).jpg", kinopoisk: kinopoisk, quality: quality)
  }

  static let movie = item(990_101, "Одиссея / The Odyssey", quality: 2160)
  static let series = item(990_102, "Пацаны / The Boys", type: "serial", kinopoisk: 8.0, imdb: 8.5)
  static let kinopoiskOnly = item(990_103, "Плетёный муж", kinopoisk: 6.9, imdb: nil)
  static let noScores = item(990_104, "Надежда", kinopoisk: nil, imdb: nil)
  static let longTitle = item(990_105, "Очень длинное название фильма, которое не помещается в две строки под постером",
                              kinopoisk: 7.1, imdb: 6.8)
  static let all = [movie, series, kinopoiskOnly, noScores, longTitle]
}
