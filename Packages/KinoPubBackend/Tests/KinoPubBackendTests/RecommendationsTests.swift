import XCTest
@testable import KinoPubBackend

final class RecommendationsTests: XCTestCase {

  private let now = Date(timeIntervalSince1970: 1_800_000_000)
  private let day: TimeInterval = 86_400

  // MARK: Fixtures

  /// History as the API returns it: newest first, one row per episode.
  private func history() throws -> [HistoryEntry] {
    let base = Int(now.timeIntervalSince1970)
    let json = """
    {"history": [
      {"time": 1500, "last_seen": \(base - 3_600), "item": {"id": 10, "title": "Тед Лассо / Ted Lasso", "type": "serial"},
       "media": {"id": 103, "number": 3, "snumber": 1, "duration": 1800}},
      {"time": 1800, "last_seen": \(base - 7_200), "item": {"id": 10, "title": "Тед Лассо / Ted Lasso", "type": "serial"},
       "media": {"id": 102, "number": 2, "snumber": 1, "duration": 1800}},
      {"time": 60, "last_seen": \(base - 86_400), "item": {"id": 20, "title": "Брошенный фильм", "type": "movie"},
       "media": {"id": 200, "duration": 6000}},
      {"time": 5800, "last_seen": \(base - 172_800), "item": {"id": 30, "title": "Дюна / Dune", "type": "movie", "year": 2021},
       "media": {"id": 300, "duration": 6000}},
      {"time": 1800, "last_seen": \(base - 7_200_000), "item": {"id": 10, "title": "Тед Лассо / Ted Lasso", "type": "serial"},
       "media": {"id": 101, "number": 1, "snumber": 1, "duration": 1800}}
    ]}
    """
    return try JSONDecoder().decode(HistoryResponse.self, from: Data(json.utf8)).history
  }

  private func signal(_ id: Int, type: String = "movie", daysAgo: Double, progress: Double? = 1, episodes: Int = 1,
                      series: Bool = false, year: Int? = nil) -> WatchSignal {
    WatchSignal(id: id, title: "Title \(id)", type: type, year: year, lastSeen: now.addingTimeInterval(-daysAgo * day),
                episodes: episodes, progress: progress, isSeries: series)
  }

  private func genre(_ id: Int, _ title: String) -> TypeClass { TypeClass(id: id, title: title, shortTitle: nil) }

  private func candidate(_ id: Int, genres: [Int], rating: Double? = 7.5, votes: Int? = 50_000,
                         countries: [Int] = []) -> Candidate {
    Candidate(id: id, genreIds: genres, countryIds: countries, year: 2020, kinopoiskRating: rating, imdbRating: nil,
              votes: votes)
  }

  // MARK: Collapse

  func testCollapse_OneSignalPerTitleNewestFirst() throws {
    let signals = WatchSignal.collapse(try history())
    XCTAssertEqual(signals.map(\.id), [10, 20, 30])
    XCTAssertEqual(signals[0].episodes, 3)
    XCTAssertTrue(signals[0].isSeries)
    XCTAssertEqual(signals[0].shortTitle, "Тед Лассо")
    XCTAssertEqual(signals[0].lastSeen, now.addingTimeInterval(-3_600))
    XCTAssertEqual(signals[1].progress ?? 0, 0.01, accuracy: 0.001)
    XCTAssertFalse(signals[2].isSeries)
  }

  func testEngagement_DroppedMovieIsZero() throws {
    let signals = WatchSignal.collapse(try history())
    XCTAssertEqual(signals[1].engagement, 0)
    XCTAssertGreaterThan(signals[2].engagement, 0.9)
    XCTAssertEqual(signals[0].engagement, 0.8, accuracy: 0.001)
  }

  func testWeight_DecaysWithAge() {
    let fresh = signal(1, daysAgo: 0).weight(now: now, rank: 0)
    let month = signal(1, daysAgo: 30).weight(now: now, rank: 0)
    XCTAssertEqual(month / fresh, 0.5, accuracy: 0.001)
  }

  func testWeight_MissingDateUsesRank() {
    let undated = WatchSignal(id: 1, title: "A", type: "movie", year: nil, lastSeen: nil, episodes: 1, progress: 1,
                              isSeries: false)
    XCTAssertGreaterThan(undated.weight(now: now, rank: 0), undated.weight(now: now, rank: 10))
  }

  // MARK: Seeds

  func testSeeds_SkipDroppedTitles() throws {
    let seeds = Recommendations.seeds(from: WatchSignal.collapse(try history()), limit: 5)
    XCTAssertEqual(seeds.map(\.id), [10, 30])
  }

  func testProfileSources_HeaviestFirst() {
    let signals = [signal(1, daysAgo: 60), signal(2, daysAgo: 1), signal(3, daysAgo: 0, progress: 0.01)]
    XCTAssertEqual(Recommendations.profileSources(from: signals, now: now, limit: 5).map(\.id), [2, 1])
  }

  // MARK: Profile

  private func profile() -> TasteProfile {
    let signals = [
      signal(1, type: "serial", daysAgo: 1, progress: nil, episodes: 8, series: true, year: 2020),
      signal(2, type: "serial", daysAgo: 5, progress: nil, episodes: 4, series: true, year: 2018),
      signal(3, daysAgo: 200, year: 1995),
      signal(4, daysAgo: 2, progress: 0.01, year: 1970)
    ]
    let features: [Int: TitleFeatures] = [
      1: TitleFeatures(id: 1, genres: [genre(1, "Комедия"), genre(2, "Драма")], countryIds: [100], type: "serial", year: 2020),
      2: TitleFeatures(id: 2, genres: [genre(1, "Комедия")], countryIds: [100, 200], type: "serial", year: 2018),
      3: TitleFeatures(id: 3, genres: [genre(3, "Ужасы")], countryIds: [300], type: "movie", year: 1995),
      4: TitleFeatures(id: 4, genres: [genre(4, "Вестерн")], countryIds: [400], type: "movie", year: 1970)
    ]
    return TasteProfile.build(signals: signals, features: features, now: now)
  }

  func testProfile_RecentEngagedGenresWin() {
    let profile = profile()
    XCTAssertTrue(profile.isUsable)
    XCTAssertEqual(profile.sampleSize, 3)
    XCTAssertEqual(profile.topGenres(2), [1, 2])
    XCTAssertEqual(profile.topGenreTitles(2), ["Комедия", "Драма"])
    XCTAssertNil(profile.genreScores[4], "a dropped movie must not shape the taste")
    XCTAssertEqual(profile.dominantType, .serial)
  }

  func testProfile_YearFloorIgnoresOldOutlier() {
    XCTAssertEqual(profile().yearFloor, 2018)
  }

  func testProfile_NotUsableWithoutFeatures() {
    let profile = TasteProfile.build(signals: [signal(1, daysAgo: 1)], features: [:], now: now)
    XCTAssertFalse(profile.isUsable)
    XCTAssertTrue(profile.queries(currentYear: 2027).isEmpty)
  }

  func testQueries_NarrowDownThenDropYear() {
    let queries = profile().queries(currentYear: 2027)
    XCTAssertEqual(queries, [
      TasteQuery(type: .serial, genreIds: [1, 2], year: "2018-2027"),
      TasteQuery(type: .serial, genreIds: [1], year: "2018-2027"),
      TasteQuery(type: .serial, genreIds: [1], year: nil)
    ])
  }

  // MARK: Ranking

  func testRank_FiltersExcludedUnratedObscureAndOffTaste() {
    let items = [
      candidate(1, genres: [1]),                    // watched
      candidate(2, genres: [1], rating: 5.9),       // badly rated
      candidate(3, genres: [1], rating: nil),       // unrated
      candidate(4, genres: [1], votes: 200),        // obscure
      candidate(5, genres: [9]),                    // not the user's genre
      candidate(6, genres: [1], votes: nil),        // vote count unknown: kept
      candidate(7, genres: [1, 2], rating: 8.5),
      candidate(7, genres: [1, 2], rating: 8.5)     // duplicate row
    ]
    let ranked = Recommendations.rankByTaste(items, candidate: { $0 }, profile: profile(), excluding: [1])
    XCTAssertEqual(ranked.map(\.id), [7, 6])
  }

  func testRank_CountryBreaksTies() {
    let items = [candidate(1, genres: [1], countries: [999]), candidate(2, genres: [1], countries: [100])]
    let ranked = Recommendations.rankByTaste(items, candidate: { $0 }, profile: profile(), excluding: [])
    XCTAssertEqual(ranked.map(\.id), [2, 1])
  }

  func testRank_ZeroRatingCountsAsUnknown() {
    let item = Candidate(id: 1, genreIds: [1], countryIds: [], year: 2020, kinopoiskRating: 0, imdbRating: 7.2, votes: 0)
    XCTAssertEqual(item.bestRating, 7.2)
    XCTAssertEqual(Recommendations.rankByTaste([item], candidate: { $0 }, profile: profile(), excluding: []).count, 1)
  }

  // MARK: Claim (dedupe between shelves)

  func testClaim_DedupesAcrossShelves() {
    var claimed: Set<Int> = [100]
    let first = Recommendations.claim([1, 2, 3, 4, 100, 5], id: { $0 }, claimed: &claimed, minCount: 2, limit: 4)
    let second = Recommendations.claim([3, 4, 5, 6, 7], id: { $0 }, claimed: &claimed, minCount: 2, limit: 4)
    XCTAssertEqual(first, [1, 2, 3, 4])
    XCTAssertEqual(second, [5, 6, 7])
    XCTAssertEqual(claimed, [100, 1, 2, 3, 4, 5, 6, 7])
  }

  func testClaim_ThinShelfIsHiddenAndClaimsNothing() {
    var claimed: Set<Int> = [1, 2]
    let thin = Recommendations.claim([1, 2, 3], id: { $0 }, claimed: &claimed, minCount: 2, limit: 10)
    XCTAssertNil(thin)
    XCTAssertEqual(claimed, [1, 2])
  }

  func testClaim_RemovesDuplicatesWithinShelf() {
    var claimed: Set<Int> = []
    XCTAssertEqual(Recommendations.claim([1, 1, 2, 2, 3], id: { $0 }, claimed: &claimed, minCount: 1, limit: 10), [1, 2, 3])
  }
}
