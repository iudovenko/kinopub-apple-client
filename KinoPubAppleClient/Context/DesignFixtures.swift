//
//  DesignFixtures.swift
//  KinoPubAppleClient
//
//  DEBUG only. `-seedFixtures YES` fills the shelf snapshots with real catalogue titles (posters from the CDN), so the loaded
//  screens can be looked at (and screenshotted by UI tests) while the server is down. Combine it with
//  `-simulateHTTPStatus 500`: the shelves then keep the seeded snapshot and never show real data mixed in.
//

#if DEBUG
import Foundation
import KinoPubBackend
@_spi(Fixtures) import KinoPubKit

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
    // Every fixture run starts on «Фильмы» (a TV's Обзор and the lists behind «Все ›» remember the last kind).
    UserDefaults.standard.removeObject(forKey: "shelfList.type")
    // …and Библиотека on its first folder (the folders follow a TV's focus, so a run may leave another one open).
    UserDefaults.standard.removeObject(forKey: BookmarksCatalog.lastFolderKey)
    let account = RecoAccountEpoch.current()
    let items = makeItems()
    let week: TimeInterval = 7 * 24 * 3600
    SnapshotCache<[MediaItem]>(name: "discover.hot", maxAge: week).save(Array(items[0..<8]), accountKey: account)
    let picks = RecommendationShelf(id: "fixture.taste", kind: .taste(genres: ["Драма", "Детектив"]),
                                    items: Array((items[2..<12] + items[0..<2])))
    RecommendationsCache<RecommendationShelf>(storage: FileRecommendationsCacheStorage()).save([picks], accountKey: account)
    SnapshotCache<[MediaItem]>(name: "discover.fresh", maxAge: week).save(Array(items[4..<12]), accountKey: account)
    SnapshotCache<[MediaItem]>(name: "discover.popular", maxAge: week).save(Array(items[2..<10].reversed()), accountKey: account)
    // A TV's Обзор has a feed per kind: the same lists, one type each.
    for type in [MediaType.movie, .serial] {
      SnapshotCache<[MediaItem]>(name: "discover.fresh.\(type.rawValue)", maxAge: week)
        .save(items.filter { $0.type == type.rawValue }.reversed(), accountKey: account)
      SnapshotCache<[MediaItem]>(name: "discover.popular.\(type.rawValue)", maxAge: week)
        .save(items.filter { $0.type == type.rawValue }, accountKey: account)
    }
    SnapshotCache<[MediaCollection]>(name: "discover.collections", maxAge: week).save(makeCollections(items), accountKey: account)
    SnapshotCache<[GenreGroup]>(name: "discover.genres", maxAge: 14 * 24 * 3600).save(fixtureGenres, accountKey: account)
    SnapshotCache<[ContinueItem]>(name: "continue", maxAge: 3 * 24 * 3600).save(continueItems(items), accountKey: account)
    SnapshotCache<[NewEpisodesEntry]>(name: NewEpisodesModel.snapshotName, maxAge: 3 * 24 * 3600).save(newEpisodes(items), accountKey: account)
  }

  private static let collectionTitles = ["Лучшие детективы", "Фантастика без спойлеров", "Сериалы на выходные",
                                         "Кино 90-х", "Тихие драмы"]

  private static func makeCollections(_ items: [MediaItem]) -> [MediaCollection] {
    collectionTitles.enumerated().compactMap { index, title -> MediaCollection? in
      // A real title's frame as the cover (the type has no public memberwise init: decode it like the API).
      let cover = items[(index * 3) % items.count].posters.wide ?? items[index].posters.medium
      let json: [String: Any] = ["id": 9000 + index, "title": title, "views": 12_000 - index * 1_500,
                                 "posters": ["medium": cover]]
      guard let data = try? JSONSerialization.data(withJSONObject: json) else { return nil }
      return try? JSONDecoder().decode(MediaCollection.self, from: data)
    }
  }

  /// «Подборки › Все» offline: the shelf's collections.
  static func collections() -> [MediaCollection]? {
    guard UserDefaults.standard.bool(forKey: "seedFixtures") else { return nil }
    return makeCollections(makeItems())
  }

  /// A seeded collection's titles (its page, the posters on its cover): six of the catalogue, from its cover's title.
  static func collectionItems(id: Int) -> [MediaItem]? {
    guard UserDefaults.standard.bool(forKey: "seedFixtures"), (9000..<9000 + collectionTitles.count).contains(id) else {
      return nil
    }
    let items = makeItems()
    let start = ((id - 9000) * 3) % items.count
    return (0..<6).map { items[(start + $0) % items.count] }
  }

  /// "Continue": two episodes, a movie, an episode up next, then three older ones (more than the iPad's five, so
  /// «Все» shows); the titles' wide frames, watched a day apart.
  private static func continueItems(_ items: [MediaItem]) -> [ContinueItem] {
    // `-fixtureNoHistory YES`: nothing to continue (the TV hero then takes a «Сейчас смотрят» title).
    if UserDefaults.standard.bool(forKey: "fixtureNoHistory") { return [] }
    let rows: [(index: Int, season: Int?, episode: Int?, time: Double, duration: Double, next: Bool)] = [
      (1, 2, 4, 1_440, 2_880, false), (7, nil, nil, 1_860, 5_760, false), (3, 1, 7, 2_160, 2_880, false), (11, 4, 2, 0, 2_700, true),
      (2, 3, 1, 600, 2_700, false), (5, 1, 3, 1_500, 2_700, false), (9, 2, 6, 2_000, 2_700, false)
    ]
    return rows.enumerated().compactMap { order, row in
      let item = items[row.index]
      let wide = item.posters.wide ?? item.posters.big
      var media: [String: Any] = ["id": item.id * 10, "duration": row.duration, "thumbnail": wide]
      if let season = row.season { media["snumber"] = season }
      if let episode = row.episode { media["number"] = episode }
      guard let data = try? JSONSerialization.data(withJSONObject: media),
            let decoded = try? JSONDecoder().decode(HistoryEntry.Media.self, from: data) else { return nil }
      let entry = HistoryEntry(time: row.time, counter: 1, lastSeen: Int(Date.now.timeIntervalSince1970) - order * 24 * 3600,
                               // The history rows carry the scores, except «Американская семейка» (shows none).
                               item: .init(id: item.id, title: item.title, type: item.type, year: item.year, posters: item.posters,
                                           imdbRating: row.index == 9 ? nil : item.imdbRating,
                                           kinopoiskRating: row.index == 9 ? nil : item.kinopoiskRating),
                               media: decoded)
      let key = row.season.map { EpisodeKey(season: $0, episode: row.episode ?? 1) }
      return ContinueItem(entry: entry, episode: key, isNext: row.next, progress: row.next ? nil : row.time / row.duration)
    }
  }

  /// The watch history (Profile): the «Продолжить» entries, the latest first.
  static func history() -> [HistoryEntry]? {
    guard UserDefaults.standard.bool(forKey: "seedFixtures") else { return nil }
    let entries = continueItems(makeItems()).map(\.entry)
    // `-fixtureFixedDates YES` (snapshot tests): the same times on every run, a day apart.
    guard UserDefaults.standard.bool(forKey: "fixtureFixedDates") else { return entries }
    return entries.enumerated().map { order, entry in
      HistoryEntry(time: entry.time, counter: entry.counter, lastSeen: 1_766_000_000 - order * 24 * 3600,
                   item: entry.item, media: entry.media)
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
    // `-fixtureTitleFails YES`: the title page goes to the (sick) server and shows its failure.
    guard UserDefaults.standard.bool(forKey: "seedFixtures"), !UserDefaults.standard.bool(forKey: "fixtureTitleFails"),
          let base = scaledItems().first(where: { $0.id == id }) else { return nil }
    var item = base
    guard base.type == "serial" else { return item }
    let names = ["Прибытие", "Туман", "Старый маяк", "Чужие берега", "Шторм", "Возвращение"]
    let wide = base.posters.wide ?? base.posters.big
    // Three qualities so the player offers «Качество»; `.invalid` never resolves, so nothing leaves the device.
    let fixtureFiles: [[String: Any]] = [("1080p", 1920, 1080, 3), ("720p", 1280, 720, 2), ("480p", 854, 480, 1)].map { quality, w, h, qid in
      // `-fixtureVideoURL <file URL>`: a local video instead, so AVKit draws its controls (layout reviews).
      let url = UserDefaults.standard.string(forKey: "fixtureVideoURL") ?? "https://fixture.invalid/\(quality).m3u8"
      return ["codec": "h264", "w": w, "h": h, "quality": quality, "quality_id": qid,
              "url": ["http": url, "hls": url, "hls4": url, "hls2": url]]
    }
    // The API's dubs, as `-fixtureVideoURL` with a master of three audio renditions («01. Дубляж (RUS)»,
    // «02. Многоголосый (RUS)», «03. Original (ENG)») has them: the player's «Озвучка» names them by studio.
    let audios: [[String: Any]] = [
      ["id": 1, "index": 1, "codec": "aac", "channels": 2, "lang": "rus",
       "type": ["id": 2, "title": "Дубляж", "short_title": "DUB"], "author": ["id": 101, "title": "Невафильм"]],
      ["id": 2, "index": 2, "codec": "aac", "channels": 6, "lang": "rus",
       "type": ["id": 4, "title": "Многоголосый", "short_title": "MVO"], "author": ["id": 102, "title": "LostFilm"]],
      ["id": 3, "index": 3, "codec": "aac", "channels": 2, "lang": ""]
    ]
    let seasons: [[String: Any]] = (1...2).map { season in
      let episodes: [[String: Any]] = names.enumerated().map { offset, name in
        let number = offset + 1
        let watched = season == 1 || number < 4
        let inProgress = season == 2 && number == 4
        return ["id": id * 100 + season * 10 + number, "title": name, "thumbnail": wide, "duration": 2_880 + number * 60,
                "tracks": 1, "number": number, "ac3": 0, "audios": audios, "watched": watched ? 1 : 0,
                "watching": ["status": watched ? 1 : (inProgress ? 0 : -1), "time": inProgress ? 1_700 : 0],
                "subtitles": [], "files": fixtureFiles]
      }
      return ["id": id * 10 + season, "title": "", "number": season, "watching": ["status": season == 1 ? 1 : 0], "episodes": episodes]
    }
    guard let data = try? JSONSerialization.data(withJSONObject: seasons),
          let decoded = try? JSONDecoder().decode([Season].self, from: data) else { return item }
    item.seasons = decoded
    return item
  }

  /// `-tvmazeSchedule YES`: the air dates of «Пацаны» (by id: the fixtures have no IMDb numbers) around
  /// `ScheduleClock.now`. Its 12 episodes aired weekly, the 13th (С2 · Э7) aired yesterday and is not here yet, the
  /// 14th airs in two days, the 15th a week later; the show goes on.
  static func schedule(id: Int) -> EpisodeSchedule? {
    guard UserDefaults.standard.bool(forKey: "seedFixtures"), UserDefaults.standard.bool(forKey: "tvmazeSchedule"),
          id >= 990_000, (id - 990_000) % 12 == 1 else { return nil }
    let calendar = ScheduleClock.calendar
    let today = calendar.date(bySettingHour: 21, minute: 0, second: 0, of: ScheduleClock.now) ?? ScheduleClock.now
    func day(_ offset: Int) -> Date { calendar.date(byAdding: .day, value: offset, to: today) ?? today }
    let aired = (0..<12).map { index in
      EpisodeSchedule.Airing(season: index / 6 + 1, number: index % 6 + 1,
                             date: day(index < 6 ? -500 + index * 7 : -50 + (index - 6) * 7))
    }
    return EpisodeSchedule(airings: aired + [.init(season: 2, number: 7, date: day(-1)), .init(season: 2, number: 8, date: day(2)),
                                             .init(season: 2, number: 9, date: day(9))], hasEnded: false)
  }

  /// Bookmark folders of the Bookmarks tab (the same as on a title page, and an empty one).
  static func bookmarks() -> [Bookmark]? {
    guard UserDefaults.standard.bool(forKey: "seedFixtures") else { return nil }
    let folders: [(Int, String)] = [(1, "Смотрю"), (2, "Избранное"), (3, "На выходные"), (4, "Пусто")]
    let json: [[String: Any]] = folders.map { id, title in
      ["id": id, "title": title, "views": 0, "count": "\(bookmarkItems(folderId: id)?.count ?? 0)",
       "created": 1_700_000_000, "updated": 1_700_000_000]
    }
    guard let data = try? JSONSerialization.data(withJSONObject: json) else { return nil }
    return try? JSONDecoder().decode([Bookmark].self, from: data)
  }

  /// Titles of a seeded bookmark folder.
  static func bookmarkItems(folderId: Int) -> [MediaItem]? {
    guard UserDefaults.standard.bool(forKey: "seedFixtures") else { return nil }
    let items = makeItems()
    switch folderId {
    case 1: return scale > 1 ? scaledItems() : Array(items.prefix(9))
    case 2: return Array(items.suffix(4))
    case 3: return Array(items[2...3])
    default: return []
    }
  }

  /// Finished downloads for the Downloads tab (nothing on disk: the rows are only to be looked at).
  static func downloads() -> [DownloadedFileInfo<DownloadMeta>]? {
    guard UserDefaults.standard.bool(forKey: "seedFixtures") else { return nil }
    // `-fixtureNoDownloads YES`: the empty state.
    if UserDefaults.standard.bool(forKey: "fixtureNoDownloads") { return [] }
    let items = makeItems()
    func entry(_ item: MediaItem, season: Int? = nil, episode: Int? = nil, title: String? = nil, size: Int64) -> DownloadedFileInfo<DownloadMeta> {
      let label = season.map { " S\($0)E\(episode ?? 0)" } ?? ""
      let meta = DownloadMeta(id: item.id, files: [], originalTitle: item.originalTitle + label,
                              localizedTitle: item.localizedTitle + label, imageUrl: item.posters.medium,
                              metadata: WatchingMetadata(id: item.id * 100 + (episode ?? 0), video: episode, season: season),
                              showTitle: season == nil ? nil : item.localizedTitle, episodeTitle: title,
                              kinopoiskRating: item.kinopoiskRating, imdbRating: item.imdbRating)
      return DownloadedFileInfo(originalURL: URL(string: "https://example.invalid/\(meta.downloadID)")!,
                                localFilename: meta.downloadID, downloadDate: Date(timeIntervalSince1970: 1_765_000_000),
                                metadata: meta, sizeOnDisk: size)
    }
    // `-fixtureScale N`: the same eight rows for each copy of the titles.
    let scaled = scaledItems()
    return (0..<scale).flatMap { copy -> [DownloadedFileInfo<DownloadMeta>] in
      let base = copy * items.count
      let boys = scaled[base + 1], office = scaled[base + 3], beast = scaled[base + 7]
      let odyssey = scaled[base + 2], wicker = scaled[base + 8]
      return [entry(boys, season: 2, episode: 1, title: "Прибытие", size: 2_100_000_000),
              entry(boys, season: 2, episode: 2, title: "Туман", size: 2_200_000_000),
              entry(boys, season: 2, episode: 3, title: "Старый маяк", size: 2_100_000_000),
              entry(beast, size: 2_100_000_000),
              entry(office, season: 1, episode: 1, size: 600_000_000),
              entry(office, season: 1, episode: 2, size: 620_000_000),
              entry(odyssey, size: 1_900_000_000),
              entry(wicker, size: 1_700_000_000)]
    }
  }

  /// Unfinished downloads in every state of the designer's board (with `-fixtureActiveDownloads YES`, and only
  /// while nothing real is downloading): failed, running, paused, waiting for Wi‑Fi, queued.
  static func activeDownloads(isActiveEmpty: Bool) -> [ActiveDownloadInfo] {
    guard isActiveEmpty, UserDefaults.standard.bool(forKey: "seedFixtures"),
          UserDefaults.standard.bool(forKey: "fixtureActiveDownloads") else { return [] }
    let items = makeItems()
    func item(_ title: String) -> MediaItem { items.first { $0.localizedTitle == title } ?? items[0] }
    func meta(_ item: MediaItem, season: Int? = nil, episode: Int? = nil, title: String? = nil) -> DownloadMeta {
      DownloadMeta(id: item.id, files: [], originalTitle: item.originalTitle, localizedTitle: item.localizedTitle,
                   imageUrl: item.posters.medium,
                   metadata: WatchingMetadata(id: item.id * 100 + (episode ?? 0), video: episode, season: season),
                   showTitle: season == nil ? nil : item.localizedTitle, episodeTitle: title)
    }
    return [
      ActiveDownloadInfo(id: "fixture.failed", metadata: meta(item("Одиссея")), state: .failed, progress: 0.4,
                         writtenBytes: 900_000_000, totalBytes: 2_300_000_000, failureReason: .diskFull),
      ActiveDownloadInfo(id: "fixture.running", metadata: meta(item("Пацаны"), season: 2, episode: 5, title: "Шторм"),
                         state: .inProgress, progress: 0.52, writtenBytes: 1_200_000_000, totalBytes: 2_300_000_000,
                         bytesPerSecond: 8_400_000, timeRemaining: 130),
      ActiveDownloadInfo(id: "fixture.paused", metadata: meta(item("Бруклин 9-9"), season: 5, episode: 13),
                         state: .paused, progress: 0.28, writtenBytes: 310_000_000, totalBytes: 1_100_000_000),
      ActiveDownloadInfo(id: "fixture.wifi", metadata: meta(item("Сердце зверя")), state: .queued, progress: 0,
                         writtenBytes: 0, totalBytes: 2_100_000_000),
      ActiveDownloadInfo(id: "fixture.queued", metadata: meta(item("Офис"), season: 3, episode: 1), state: .queued,
                         progress: 0, writtenBytes: 0, totalBytes: 1_400_000_000)
    ]
  }

  /// The account on the Profile tab.
  static func user() -> UserData? {
    // `-fixtureNoUser YES`: the account does not load (the sick server answers), as in the error state.
    guard UserDefaults.standard.bool(forKey: "seedFixtures"),
          !UserDefaults.standard.bool(forKey: "fixtureNoUser") else { return nil }
    // `-fixtureFixedDates YES` (snapshot tests): a fixed end date, so «до …» on Profile does not change every day.
    let end = UserDefaults.standard.bool(forKey: "fixtureFixedDates")
      ? 1_803_081_600 : Date().addingTimeInterval(62 * 86_400).timeIntervalSince1970
    let json: [String: Any] = ["username": "kinofan", "reg_date": 1_500_000_000,
                               "settings": ["show_erotic": false, "show_uncertain": true],
                               "subscription": ["active": true, "end_time": end, "days": 62.4],
                               "profile": ["name": "kinofan", "avatar": ""]]
    guard let data = try? JSONSerialization.data(withJSONObject: json) else { return nil }
    return try? JSONDecoder().decode(UserData.self, from: data)
  }

  /// «Похожее» of a seeded title page: the other seeded titles.
  static func similar(id: Int) -> [MediaItem]? {
    guard UserDefaults.standard.bool(forKey: "seedFixtures"), id >= 990_000 else { return nil }
    return makeItems().filter { $0.id != id }
  }

  /// A catalog of the seeded titles of one kind (`-fixtureCatalog YES` with `-seedFixtures`): the catalog grid and
  /// its filters are checked offline. Its own flag: the seeded iPad tests expect the catalog to fail.
  static let fixtureGenres = ["Драма", "Комедия", "Детектив", "Фантастика", "Триллер", "Боевик", "Мелодрама", "Ужасы",
                              "Приключения", "Семейный"].enumerated().map { GenreGroup(title: $0.element, ids: [100 + $0.offset]) }

  /// The filter sheet's genres and countries offline (with the catalog fixture only: under plain `-seedFixtures` the
  /// iPad tests expect them to fail).
  static func facets() -> (genres: [GenreGroup], countries: [Country])? {
    guard UserDefaults.standard.bool(forKey: "seedFixtures"), UserDefaults.standard.bool(forKey: "fixtureCatalog")
    else { return nil }
    let countries = ["США", "Великобритания", "Россия", "Франция", "Германия"].enumerated()
      .map { Country(id: 200 + $0.offset, title: $0.element) }
    return (fixtureGenres, countries)
  }

  static func catalog(type: MediaType?) -> ItemsPage? {
    guard UserDefaults.standard.bool(forKey: "seedFixtures"), UserDefaults.standard.bool(forKey: "fixtureCatalog")
    else { return nil }
    return ItemsPage(items: scaledItems().filter { type == nil || $0.type == type?.rawValue }, pagination: nil)
  }

  /// «Все ›» of a shelf offline (`-fixtureCatalog YES`): the seeded titles of the kind, every page in one.
  static func shelfList(type: MediaType, filter: CatalogFilter) -> ItemsPage? {
    guard UserDefaults.standard.bool(forKey: "seedFixtures"), UserDefaults.standard.bool(forKey: "fixtureCatalog")
    else { return nil }
    let items = filter.apply(to: scaledItems().filter { $0.type == type.rawValue })
    return ItemsPage(items: items, pagination: Pagination(total: 1, current: 1, perpage: 20, totalItems: items.count))
  }

  /// Search over the seeded titles (by either title, case ignored), so the search screen is checked offline.
  static func search(query: String, type: MediaType?) -> ItemsPage? {
    guard UserDefaults.standard.bool(forKey: "seedFixtures") else { return nil }
    let needle = query.lowercased()
    let items = makeItems().filter { item in
      (type == nil || item.type == type?.rawValue)
        && (item.localizedTitle.lowercased().contains(needle) || item.originalTitle.lowercased().contains(needle))
    }
    return ItemsPage(items: items, pagination: nil)
  }

  /// An actor's or director's titles offline: the seeded titles that list the person, through the same exact-name
  /// filter as the server's answer (`PersonFilmography`), so a cast chip on a fixture title page opens a page of
  /// posters instead of the error of the silent server.
  static func filmography(_ query: PersonQuery) -> [MediaItem]? {
    guard UserDefaults.standard.bool(forKey: "seedFixtures") else { return nil }
    return PersonFilmography.filter(makeItems(), for: query)
  }

  /// Marks on some of the seeded posters, one of each kind, so the overlay can be looked at.
  static func statuses() -> [Int: WatchStatus] {
    guard UserDefaults.standard.bool(forKey: "seedFixtures") else { return [:] }
    let marks: [Int: WatchStatus] = [
      1: WatchStatus(watched: true),
      2: WatchStatus(progress: 0.45),
      3: WatchStatus(progress: 0.5, episodesWatched: 5, episodesTotal: 10),
      4: WatchStatus(downloaded: true),
      5: WatchStatus(watched: true, downloaded: true),
      6: WatchStatus(episodesWatched: 2, episodesTotal: 8)
    ]
    // Copies (`-fixtureScale`) carry the marks of their original: by `id % 12`.
    return Dictionary(uniqueKeysWithValues: (0..<12 * scale).compactMap { n in marks[n % 12].map { (990_000 + n, $0) } })
  }

  // MARK: - Scale and a moving download (performance runs, docs/specs/swiftui-review-round1.md step 0.5)

  /// `-fixtureScale N`: the catalog, folder «Смотрю» and Downloads hold N × 12 titles (copy k of title i has id
  /// 990_000 + 12k + i, so `id % 12` names the original). 1 without the flag: nothing changes.
  static var scale: Int { max(1, UserDefaults.standard.integer(forKey: "fixtureScale")) }

  static func scaledItems() -> [MediaItem] { makeItems(copies: scale) }

  /// `-fixtureDownloadProgress YES`: one download that moves 1 % every 0.3 s through the real progress path
  /// (`objectWillChange` → `DownloadsCatalog.progressTick`); nothing is fetched. One per process.
  @MainActor static let progressDownload: Download<DownloadMeta>? = {
    guard UserDefaults.standard.bool(forKey: "seedFixtures"),
          UserDefaults.standard.bool(forKey: "fixtureDownloadProgress") else { return nil }
    let item = makeItems()[5]
    let meta = DownloadMeta(id: item.id, files: [], originalTitle: item.originalTitle, localizedTitle: item.localizedTitle,
                            imageUrl: item.posters.medium, metadata: WatchingMetadata(id: item.id * 100 + 1, video: 1, season: 1),
                            showTitle: item.localizedTitle, episodeTitle: "Пилот",
                            kinopoiskRating: item.kinopoiskRating, imdbRating: item.imdbRating)
    return .fixture(id: "fixture-progress", metadata: meta, totalBytes: 1_800_000_000)
  }()

  @MainActor private static var progressTicker: Task<Void, Never>?

  @MainActor static func startProgressTicker() {
    guard progressTicker == nil, let download = progressDownload else { return }
    progressTicker = Task { @MainActor in
      while !Task.isCancelled {
        try? await Task.sleep(for: .milliseconds(300))
        download.advanceFixture(by: 0.01)
      }
    }
  }

  /// Real catalogue titles (kino.pub ids, names, plots) under local ids, so nothing reaches the server; their
  /// posters and frames come from the image CDN, which stays up when the API is down.
  static func makeItems(copies: Int = 1) -> [MediaItem] {
    let titles: [(id: Int, title: String, year: Int, type: String, imdb: Double, plot: String)] = [
      (9169, "Бруклин 9-9", 2013, "serial", 8.4, "История о том, что происходит, когда у детектива, не воспринимающего ничего серьезно, появляется новый руководитель, который хочет, чтобы он рос и с уважением относился к своей должности."),
      (52759, "Пацаны", 2019, "serial", 8.5, "Действие сериала разворачивается в мире, где существуют супергерои. Именно они являются настоящими звездами."),
      (128776, "Одиссея", 2026, "movie", 8.3, "Прошло уже восемь лет после падения Трои, а царица Итаки Пенелопа всё ещё ждёт возвращения Одиссея из военного похода."),
      (13333, "Офис", 2001, "serial", 8.5, "Действие сериала разворачивается в региональном офисе компании, торгующей бумагой… Зрителю предлагается посмотреть на жизнь офисных работников изнутри, в стиле реалити-шоу — события и происшествия комментируются их участниками. Менеджер Дэвид Брент считает себя лучшим начальником, другом и философом, хотя подчинённые давно устали от его шуток и бесконечных речей о командном духе. Его заместитель Гарет мечтает о власти и относится к правилам техники безопасности как к военному уставу, а продавец Тим коротает дни, подшучивая над Гаретом и переглядываясь с секретаршей Дон. Над филиалом нависает угроза сокращения: руководство компании собирается объединить офисы, и каждый сотрудник пытается понять, останется ли у него работа. Камера документалистов фиксирует неловкие паузы, провальные корпоративы, тренинги, собеседования и попытки Брента произвести впечатление на начальство из головного офиса. Постепенно за комедией неловких ситуаций проступает история о людях, которые застряли на нелюбимой работе в сером городке и боятся что-то изменить в своей жизни. Тим всё чаще думает о том, чтобы бросить продажи и вернуться к учёбе, Дон откладывает свадьбу и свои мечты об иллюстрации, а Брент всё отчаяннее цепляется за роль души компании."),
      (128626, "Обитель зла", 2026, "movie", 7.4, "Медицинский курьер закончил смену и уже собирался домой к своей девушке, как вдруг подворачивается ещё один срочный заказ с двойной оплатой."),
      (8738, "Рик и Морти", 2013, "serial", 9, "В центре сюжета - школьник по имени Морти и его дедушка Рик. Морти - самый обычный мальчик, который ничем не отличается от своих сверстников."),
      (16083, "Задержка в развитии", 2003, "serial", 8.6, "Это история богатой семьи, потерявшей всё, и одного сына, которому ничего не оставалось, кроме как не дать этой семье развалиться. На первый взгляд, Майкл Блут – единственный нормальный в семействе чокнутых."),
      (128746, "Сердце зверя", 2026, "movie", 7, "Спецназовец в отставке Джеймс Белмонт и его боевой пёс Один, травмированные на войне, путешествуют на небольшом самолёте по Аляске."),
      (129349, "Плетёный муж", 2026, "movie", 7.2, "Одинокая рыбачка, живущая на окраине небольшой прибрежной деревни, всю жизнь терпит насмешки от своих соседей. Однажды, устав от одиночества, она обращается к местному корзинщику и заказывает себе мужа, сплетённого из лозы."),
      (11113, "Американская семейка", 2009, "serial", 8.5, "Джей Притчетт познакомился со сногсшибательной колумбийкой Глорией, когда она в бикини подавала ему коктейли на вечеринке, которую он устроил в день ухода его первой жены."),
      (128161, "Надежда", 2026, "movie", 6.5, "Что-то странное творится в тихом приграничном городке Хоуп-Харбор. Сначала обнаруживают изуродованные трупы коров, а затем и погибших жуткой смертью людей."),
      (14461, "Вице-президент", 2012, "serial", 8.4, "Главная героиня сериала – бывший сенатор Селина Майер, которая стала вице-президентом. Как оказалось, новая должность – совсем не такая, какой её представляла Майер, хотя многие её предупреждали об этом.")
    ]
    // Cast and crew of two titles, so the people section of a title page can be looked at.
    let people: [Int: (cast: String, director: String)] = [
      52759: ("Карл Урбан, Джек Куэйд, Энтони Старр, Эрин Мориарти, Доминик МакЭлиготт, Джесси Ашер, Чейс Кроуфорд, Лаз Алонсо",
              "Филип Шпраунг, Эрик Крипке"),
      128746: ("Джеральд Батлер, Сэм Нил, Кейт Бланшетт", "Марк Форстер")
    ]
    // Kinopoisk by kino.pub id. «Плетёный муж» has only Kinopoisk (its IMDb is dropped below), «Надежда» has neither:
    // the cards show what there is and nothing in place of a missing score.
    let kinopoisk: [Int: Double] = [9169: 8.1, 52759: 8.0, 128776: 7.9, 13333: 8.6, 128626: 6.5, 8738: 8.8, 16083: 8.5,
                                    128746: 7.4, 129349: 6.9, 11113: 7.6, 14461: 7.8]
    let noIMDb: Set<Int> = [129349, 128161]
    // Original titles as the API sends them («Русское / Original»); «Надежда» has none.
    let originals: [String: String] = ["Бруклин 9-9": "Brooklyn Nine-Nine", "Пацаны": "The Boys", "Одиссея": "The Odyssey", "Офис": "The Office", "Обитель зла": "Resident Evil", "Рик и Морти": "Rick and Morty", "Задержка в развитии": "Arrested Development", "Сердце зверя": "Heart of the Beast", "Плетёный муж": "Wicker", "Американская семейка": "Modern Family", "Вице-президент": "Veep"]
    // 4K masters (the badge on the poster).
    let fourK: Set<Int> = [128776, 128626, 128746]
    return (0..<titles.count * max(1, copies)).map { n in
      let index = n % titles.count, entry = titles[index]
      return MediaItem.fixture(id: 990_000 + n, title: originals[entry.title].map { "\(entry.title) / \($0)" } ?? entry.title, year: entry.year, type: entry.type,
                        poster: "https://m.staticpop.net/poster/item/big/\(entry.id).jpg",
                        imdb: noIMDb.contains(entry.id) ? 0 : entry.imdb,
                        views: 2_000 - index * 120, plot: entry.plot,
                        wide: "https://m.staticpop.net/poster/item/wide/\(entry.id).jpg",
                        cast: people[entry.id]?.cast ?? "", director: people[entry.id]?.director ?? "",
                        kinopoisk: kinopoisk[entry.id], quality: fourK.contains(entry.id) ? 2160 : 1080)
    }
  }
}
#endif
