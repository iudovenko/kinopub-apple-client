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

  /// Set while the on-disk snapshots hold made-up titles.
  private static let seededKey = "designFixtures.seeded"

  static func seedIfRequested() {
    guard UserDefaults.standard.bool(forKey: "seedFixtures") else {
      // A normal launch after a fixture run: the made-up shelves and marks must not pass for real data (a sick
      // server would otherwise keep them, since an unreachable server never replaces a snapshot).
      if UserDefaults.standard.bool(forKey: seededKey) {
        SnapshotCache<[String]>.clearAll()
        RecommendationsStore.wipeDiskCache()
        UserDefaults.standard.removeObject(forKey: seededKey)
      }
      return
    }
    UserDefaults.standard.set(true, forKey: seededKey)
    let account = RecoAccountEpoch.current()
    let items = makeItems()
    let week: TimeInterval = 7 * 24 * 3600
    SnapshotCache<[MediaItem]>(name: "discover.hot", maxAge: week).save(Array(items[0..<8]), accountKey: account)
    let picks = RecommendationShelf(id: "fixture.taste", kind: .taste(genres: ["Драма", "Детектив"]),
                                    items: Array((items[2..<12] + items[0..<2])))
    RecommendationsCache<RecommendationShelf>(storage: FileRecommendationsCacheStorage()).save([picks], accountKey: account)
    SnapshotCache<[MediaItem]>(name: "discover.fresh", maxAge: week).save(Array(items[4..<12]), accountKey: account)
    SnapshotCache<[MediaItem]>(name: "discover.popular", maxAge: week).save(Array(items[2..<10].reversed()), accountKey: account)
    let collections = ["Лучшие детективы", "Фантастика без спойлеров", "Сериалы на выходные", "Кино 90-х", "Тихие драмы"]
      .enumerated().map { MediaCollection(id: 9000 + $0.offset, title: $0.element) }
    SnapshotCache<[MediaCollection]>(name: "discover.collections", maxAge: week).save(collections, accountKey: account)
    let genres = ["Драма", "Комедия", "Детектив", "Фантастика", "Триллер", "Боевик", "Мелодрама", "Ужасы", "Приключения",
                  "Семейный"].enumerated().map { GenreGroup(title: $0.element, ids: [100 + $0.offset]) }
    SnapshotCache<[GenreGroup]>(name: "discover.genres", maxAge: 14 * 24 * 3600).save(genres, accountKey: account)
    SnapshotCache<[ContinueItem]>(name: "continue", maxAge: 3 * 24 * 3600).save(continueItems(items), accountKey: account)
    SnapshotCache<[NewEpisodesEntry]>(name: "newEpisodes", maxAge: 3 * 24 * 3600).save(newEpisodes(items), accountKey: account)
  }

  /// "Continue": two episodes, a movie, an episode up next; wide frames painted like the posters.
  private static func continueItems(_ items: [MediaItem]) -> [ContinueItem] {
    let rows: [(index: Int, season: Int?, episode: Int?, time: Double, duration: Double, next: Bool)] = [
      (1, 2, 4, 1_440, 2_880, false), (7, nil, nil, 1_860, 5_760, false), (3, 1, 7, 2_160, 2_880, false), (11, 4, 2, 0, 2_700, true)
    ]
    return rows.compactMap { row in
      let item = items[row.index]
      let wide = posterFile(index: row.index, title: item.localizedTitle, wide: true)
      var media: [String: Any] = ["id": item.id * 10, "duration": row.duration, "thumbnail": wide]
      if let season = row.season { media["snumber"] = season }
      if let episode = row.episode { media["number"] = episode }
      guard let data = try? JSONSerialization.data(withJSONObject: media),
            let decoded = try? JSONDecoder().decode(HistoryEntry.Media.self, from: data) else { return nil }
      let entry = HistoryEntry(time: row.time, counter: 1, lastSeen: Int(Date.now.timeIntervalSince1970),
                               item: .init(id: item.id, title: item.title, type: item.type, year: item.year, posters: item.posters),
                               media: decoded)
      let key = row.season.map { EpisodeKey(season: $0, episode: row.episode ?? 1) }
      return ContinueItem(entry: entry, episode: key, isNext: row.next, progress: row.next ? nil : row.time / row.duration)
    }
  }

  private static func newEpisodes(_ items: [MediaItem]) -> [NewEpisodesEntry] {
    [(5, 3, 8, 3, false), (0, 2, 2, 1, true), (9, 5, 1, 2, false), (6, 3, 3, 1, false)].compactMap { index, season, episode, unwatched, fresh in
      let json: [String: Any] = ["showId": items[index].id, "unwatched": unwatched,
                                 "next": ["season": season, "episode": episode], "isFresh": fresh]
      guard let data = try? JSONSerialization.data(withJSONObject: json),
            let summary = try? JSONDecoder().decode(NewEpisodesSummary.self, from: data) else { return nil }
      return NewEpisodesEntry(item: items[index], summary: summary)
    }
  }

  /// Bookmark folders of a seeded title page: the item sits in the first one.
  static func bookmarkFolders(id: Int) -> [BookmarkFolderMembership]? {
    guard UserDefaults.standard.bool(forKey: "seedFixtures"), id >= 990_000 else { return nil }
    return [BookmarkFolderMembership(id: 1, title: "Смотрю", isMember: true),
            BookmarkFolderMembership(id: 2, title: "Избранное", isMember: false),
            BookmarkFolderMembership(id: 3, title: "На выходные", isMember: false)]
  }

  /// The title page of a seeded title (the server is not asked): series get two seasons of episodes, some
  /// watched, one half-way.
  static func details(id: Int) -> MediaItem? {
    guard UserDefaults.standard.bool(forKey: "seedFixtures"), let base = makeItems().first(where: { $0.id == id }) else { return nil }
    var item = MediaItem.fixture(id: base.id, title: base.title, year: base.year, type: base.type, poster: base.posters.medium,
                                 imdb: base.imdbRating, views: base.views,
                                 plot: "Рыбацкий посёлок на северном берегу живёт по правилам моря. Когда в гавань приходит корабль без экипажа, местным приходится решать, кому они доверяют.")
    guard base.type == "serial" else { return item }
    let names = ["Прибытие", "Туман", "Старый маяк", "Чужие берега", "Шторм", "Возвращение"]
    let wide = posterFile(index: (id - 990_000), title: base.localizedTitle, wide: true)
    let seasons: [[String: Any]] = (1...2).map { season in
      let episodes: [[String: Any]] = names.enumerated().map { offset, name in
        let number = offset + 1
        let watched = season == 1 || number < 4
        let inProgress = season == 2 && number == 4
        return ["id": id * 100 + season * 10 + number, "title": name, "thumbnail": wide, "duration": 2_880 + number * 60,
                "tracks": 1, "number": number, "ac3": 0, "audios": [], "watched": watched ? 1 : 0,
                "watching": ["status": watched ? 1 : (inProgress ? 0 : -1), "time": inProgress ? 1_700 : 0],
                "subtitles": [], "files": []]
      }
      return ["id": id * 10 + season, "title": "", "number": season, "watching": ["status": season == 1 ? 1 : 0], "episodes": episodes]
    }
    guard let data = try? JSONSerialization.data(withJSONObject: seasons),
          let decoded = try? JSONDecoder().decode([Season].self, from: data) else { return item }
    item.seasons = decoded
    return item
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
    return titles.enumerated().map { index, entry in
      MediaItem.fixture(id: 990_000 + index, title: entry.0, year: entry.1, type: entry.2,
                        poster: posterFile(index: index, title: entry.0, wide: false), imdb: entry.3, views: 2_000 - index * 120)
    }
  }

  private static let palette: [(UIColor, UIColor, UIColor)] = [
    (.init(red: 0.66, green: 0.38, blue: 0.16, alpha: 1), .init(red: 0.14, green: 0.07, blue: 0.04, alpha: 1), .init(red: 1, green: 0.85, blue: 0.6, alpha: 1)),
    (.init(red: 0.17, green: 0.48, blue: 0.42, alpha: 1), .init(red: 0.04, green: 0.14, blue: 0.2, alpha: 1), .init(red: 0.96, green: 0.79, blue: 0.36, alpha: 1)),
    (.init(red: 0.18, green: 0.29, blue: 0.54, alpha: 1), .init(red: 0.04, green: 0.06, blue: 0.13, alpha: 1), .init(red: 0.5, green: 0.82, blue: 1, alpha: 1)),
    (.init(red: 0.36, green: 0.23, blue: 0.54, alpha: 1), .init(red: 0.08, green: 0.04, blue: 0.14, alpha: 1), .init(red: 1, green: 0.56, blue: 0.69, alpha: 1)),
    (.init(red: 0.25, green: 0.49, blue: 0.23, alpha: 1), .init(red: 0.05, green: 0.12, blue: 0.07, alpha: 1), .init(red: 0.85, green: 0.95, blue: 0.48, alpha: 1)),
    (.init(red: 0.11, green: 0.44, blue: 0.54, alpha: 1), .init(red: 0.03, green: 0.08, blue: 0.11, alpha: 1), .init(red: 0.71, green: 0.94, blue: 1, alpha: 1))
  ]

  /// A painted poster (2:3) or frame (16:9) on disk, made once; returns its file URL.
  private static func posterFile(index: Int, title: String, wide: Bool) -> String {
    let dir = URL.cachesDirectory.appending(path: "DesignFixtures", directoryHint: .isDirectory)
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    let file = dir.appending(path: "\(wide ? "wide" : "poster")-\(index).png")
    if !FileManager.default.fileExists(atPath: file.path) {
      let size = wide ? CGSize(width: 768, height: 432) : CGSize(width: 340, height: 510)
      try? paintPoster(title: title, colors: palette[index % palette.count], size: size).write(to: file)
    }
    return file.absoluteString
  }

  private static func paintPoster(title: String, colors: (UIColor, UIColor, UIColor), size: CGSize) -> Data {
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
