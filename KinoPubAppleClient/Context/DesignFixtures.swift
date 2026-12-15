//
//  DesignFixtures.swift
//  KinoPubAppleClient
//
//  DEBUG only. `-seedFixtures YES` fills the shelf snapshots with made-up titles and painted posters, so the loaded
//  screens can be looked at (and screenshotted by UI tests) while the server is down. Combine it with
//  `-simulateHTTPStatus 500`: the shelves then keep the seeded snapshot and never show real data mixed in.
//

#if DEBUG
import UIKit
import KinoPubBackend

enum DesignFixtures {

  static func seedIfRequested() {
    guard UserDefaults.standard.bool(forKey: "seedFixtures") else { return }
    let account = RecoAccountEpoch.current()
    let items = makeItems()
    let week: TimeInterval = 7 * 24 * 3600
    SnapshotCache<[MediaItem]>(name: "discover.hot", maxAge: week).save(Array(items[0..<8]), accountKey: account)
    SnapshotCache<[MediaItem]>(name: "discover.fresh", maxAge: week).save(Array(items[4..<12]), accountKey: account)
    SnapshotCache<[MediaItem]>(name: "discover.popular", maxAge: week).save(Array(items[2..<10].reversed()), accountKey: account)
    let collections = ["Лучшие детективы", "Фантастика без спойлеров", "Сериалы на выходные", "Кино 90-х", "Тихие драмы"]
      .enumerated().map { MediaCollection(id: 9000 + $0.offset, title: $0.element) }
    SnapshotCache<[MediaCollection]>(name: "discover.collections", maxAge: week).save(collections, accountKey: account)
    let genres = ["Драма", "Комедия", "Детектив", "Фантастика", "Триллер", "Боевик", "Мелодрама", "Ужасы", "Приключения",
                  "Семейный"].enumerated().map { GenreGroup(title: $0.element, ids: [100 + $0.offset]) }
    SnapshotCache<[GenreGroup]>(name: "discover.genres", maxAge: 14 * 24 * 3600).save(genres, accountKey: account)
  }

  /// Marks on some of the seeded posters, one of each kind, so the overlay can be looked at.
  static func statuses() -> [Int: WatchStatus] {
    guard UserDefaults.standard.bool(forKey: "seedFixtures") else { return [:] }
    return [
      990_001: WatchStatus(watched: true),
      990_002: WatchStatus(progress: 0.45),
      990_003: WatchStatus(progress: 0.5, episodesWatched: 5, episodesTotal: 10),
      990_004: WatchStatus(downloaded: true),
      990_005: WatchStatus(watched: true, downloaded: true),
      990_006: WatchStatus(episodesWatched: 2, episodesTotal: 8)
    ]
  }

  /// Fictional titles, each with a poster painted like the design mock-ups (a gradient, a glow, the name).
  static func makeItems() -> [MediaItem] {
    let titles: [(String, Int, String, Double)] = [
      ("Ночная смена", 2025, "serial", 7.8), ("Тихая гавань", 2025, "serial", 8.1), ("Соль земли", 2024, "movie", 7.4),
      ("Последний рейс", 2024, "serial", 7.9), ("Тени июля", 2023, "movie", 7.1), ("Стеклянный дом", 2025, "serial", 8.3),
      ("Эхо в горах", 2022, "serial", 7.6), ("Северный ветер", 2024, "movie", 7.0), ("Лето у моря", 2023, "movie", 6.8),
      ("Долгий путь домой", 2021, "serial", 8.0), ("Код «Феникс»", 2025, "movie", 7.2), ("Город без сна", 2024, "serial", 7.7)
    ]
    let palette: [(UIColor, UIColor, UIColor)] = [
      (.init(red: 0.66, green: 0.38, blue: 0.16, alpha: 1), .init(red: 0.14, green: 0.07, blue: 0.04, alpha: 1), .init(red: 1, green: 0.85, blue: 0.6, alpha: 1)),
      (.init(red: 0.17, green: 0.48, blue: 0.42, alpha: 1), .init(red: 0.04, green: 0.14, blue: 0.2, alpha: 1), .init(red: 0.96, green: 0.79, blue: 0.36, alpha: 1)),
      (.init(red: 0.18, green: 0.29, blue: 0.54, alpha: 1), .init(red: 0.04, green: 0.06, blue: 0.13, alpha: 1), .init(red: 0.5, green: 0.82, blue: 1, alpha: 1)),
      (.init(red: 0.36, green: 0.23, blue: 0.54, alpha: 1), .init(red: 0.08, green: 0.04, blue: 0.14, alpha: 1), .init(red: 1, green: 0.56, blue: 0.69, alpha: 1)),
      (.init(red: 0.25, green: 0.49, blue: 0.23, alpha: 1), .init(red: 0.05, green: 0.12, blue: 0.07, alpha: 1), .init(red: 0.85, green: 0.95, blue: 0.48, alpha: 1)),
      (.init(red: 0.11, green: 0.44, blue: 0.54, alpha: 1), .init(red: 0.03, green: 0.08, blue: 0.11, alpha: 1), .init(red: 0.71, green: 0.94, blue: 1, alpha: 1))
    ]
    let dir = URL.cachesDirectory.appending(path: "DesignFixtures", directoryHint: .isDirectory)
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    return titles.enumerated().map { index, entry in
      let file = dir.appending(path: "poster-\(index).png")
      if !FileManager.default.fileExists(atPath: file.path) {
        try? paintPoster(title: entry.0, colors: palette[index % palette.count]).write(to: file)
      }
      return MediaItem.fixture(id: 990_000 + index, title: entry.0, year: entry.1, type: entry.2,
                               poster: file.absoluteString, imdb: entry.3, views: 2_000 - index * 120)
    }
  }

  private static func paintPoster(title: String, colors: (UIColor, UIColor, UIColor)) -> Data {
    let size = CGSize(width: 340, height: 510)
    return UIGraphicsImageRenderer(size: size).pngData { context in
      let cg = context.cgContext
      let space = CGColorSpaceCreateDeviceRGB()
      if let gradient = CGGradient(colorsSpace: space, colors: [colors.0.cgColor, colors.1.cgColor] as CFArray, locations: [0, 1]) {
        cg.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: size.width * 0.6, y: size.height), options: [])
      }
      let glow = colors.2.withAlphaComponent(0.8).cgColor
      if let radial = CGGradient(colorsSpace: space, colors: [glow, colors.2.withAlphaComponent(0).cgColor] as CFArray, locations: [0, 1]) {
        let center = CGPoint(x: size.width * 0.7, y: size.height * 0.26)
        cg.drawRadialGradient(radial, startCenter: center, startRadius: 0, endCenter: center, endRadius: size.width * 0.45, options: [])
      }
      let style = NSMutableParagraphStyle()
      style.alignment = .center
      let attributes: [NSAttributedString.Key: Any] = [
        .font: UIFont.systemFont(ofSize: 38, weight: .heavy),
        .foregroundColor: UIColor.white,
        .paragraphStyle: style
      ]
      title.uppercased().draw(in: CGRect(x: 24, y: size.height * 0.3, width: size.width - 48, height: 200), withAttributes: attributes)
    }
  }
}
#endif
