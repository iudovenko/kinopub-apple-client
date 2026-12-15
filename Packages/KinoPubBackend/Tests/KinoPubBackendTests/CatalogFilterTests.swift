import XCTest
@testable import KinoPubBackend

final class CatalogFilterTests: XCTestCase {

  private let builder = RequestBuilder(baseURL: URL(string: "https://api.example.com")!)
  private var year: Int { CatalogFilter.maxYear }

  private func item(id: Int = 1, type: String = "movie", year: Int = 2020, genres: [Int] = [1], countries: [Int] = [1],
                    kp: Double? = 7, imdb: Double? = 7, quality: Int = 1080, views: Int = 0,
                    createdAt: Int = 0) -> MediaItem {
    let json: [String: Any?] = [
      "id": id, "type": type, "subtype": "", "title": "T\(id)", "year": year, "cast": "", "director": "",
      "genres": genres.map { ["id": $0, "title": "g\($0)"] },
      "countries": countries.map { ["id": $0, "title": "c\($0)"] },
      "duration": ["average": 0, "total": 0], "langs": 0, "quality": quality, "plot": "",
      "imdb_rating": imdb, "kinopoisk_rating": kp, "rating": 0, "rating_votes": 0, "rating_percentage": 0,
      "views": views, "comments": 0, "posters": ["small": "", "medium": "", "big": "", "wide": ""],
      "finished": true, "advert": false, "poor_quality": false, "created_at": createdAt, "updated_at": 0
    ]
    let data = try! JSONSerialization.data(withJSONObject: json.compactMapValues { $0 })
    return try! JSONDecoder().decode(MediaItem.self, from: data)
  }

  // MARK: - Active count / reset

  func testDefaultFilterIsInactive() {
    let filter = CatalogFilter()
    XCTAssertFalse(filter.isActive)
    XCTAssertTrue(filter.isDefault)
    XCTAssertEqual(filter.activeCount, 0)
  }

  func testActiveCountCountsEachCriterionOnce() {
    var filter = CatalogFilter()
    filter.type = .serial
    filter.genreIds = [1, 2, 3]
    filter.countryIds = [5]
    filter.yearFrom = 1990
    filter.yearTo = 1999
    filter.kinopoiskFrom = 7
    filter.imdbFrom = 7
    filter.quality = .uhd
    XCTAssertEqual(filter.activeCount, 7)
  }

  func testSortIsNotACriterionButMakesFilterNonDefault() {
    var filter = CatalogFilter()
    filter.sort = .rating
    XCTAssertEqual(filter.activeCount, 0)
    XCTAssertFalse(filter.isActive)
    XCTAssertFalse(filter.isDefault)
  }

  func testReset() {
    var filter = CatalogFilter(type: .movie, yearFrom: 2000, genreIds: [1], kinopoiskFrom: 8, sort: .year)
    filter.reset()
    XCTAssertTrue(filter.isDefault)
  }

  // MARK: - Year

  func testYearPresets() {
    var filter = CatalogFilter()
    filter.setYear(.thisYear)
    XCTAssertEqual(filter.serverYear, "\(year)")
    XCTAssertEqual(filter.yearPreset, .thisYear)
    filter.setYear(.lastYear)
    XCTAssertEqual(filter.serverYear, "\(year - 1)")
    filter.setYear(.decade(1990))
    XCTAssertEqual(filter.serverYear, "1990-1999")
    XCTAssertEqual(filter.yearPreset, .decade(1990))
    filter.setYear(nil)
    XCTAssertNil(filter.serverYear)
    XCTAssertFalse(filter.yearActive)
  }

  func testOneSidedYearRangeIsClosedWithBounds() {
    XCTAssertEqual(CatalogFilter(yearFrom: 2015).serverYear, "2015-\(year)")
    XCTAssertEqual(CatalogFilter(yearTo: 1950).serverYear, "\(CatalogFilter.minYear)-1950")
    XCTAssertNil(CatalogFilter(yearFrom: 2015).yearPreset)
  }

  // MARK: - Server query

  func testDiscoverQueryCarriesServerSideCriteria() {
    let filter = CatalogFilter(type: .serial, yearFrom: 2010, yearTo: 2019, genreIds: [3, 1], countryIds: [9, 2],
                               kinopoiskFrom: 7, quality: .hd, sort: .rating)
    let query = filter.discoverQuery
    XCTAssertEqual(query.type, .serial)
    XCTAssertEqual(query.genreIds, [1, 3])
    XCTAssertEqual(query.countryIds, [2, 9])
    XCTAssertEqual(query.year, "2010-2019")
    XCTAssertEqual(query.sort, .rating)
    XCTAssertTrue(query.descending)
  }

  func testDiscoverQueryBuildsRequestURL() {
    let filter = CatalogFilter(type: .movie, yearFrom: 1990, yearTo: 1999, genreIds: [3, 1], countryIds: [2],
                               sort: .popular)
    let query = filter.discoverQuery
    let encoded = SortParameter.encode(query.sort!.rawValue, descending: query.descending, style: .minusPrefix)
    let url = builder.build(with: query.request(sortValue: encoded, page: 2))?.url
    let items = URLComponents(url: url!, resolvingAgainstBaseURL: false)?.queryItems ?? []
    let params = Dictionary(uniqueKeysWithValues: items.map { ($0.name, $0.value ?? "") })
    XCTAssertEqual(url?.path, "/v1/items")
    XCTAssertEqual(params, ["type": "movie", "genre": "1,3", "country": "2", "year": "1990-1999",
                            "sort": "-watchers", "page": "2"])
  }

  func testRelevanceSortKeepsServerDefault() {
    let query = CatalogFilter(genreIds: [1]).discoverQuery
    XCTAssertNil(query.sort)
    XCTAssertFalse(query.descending)
  }

  func testSafeQueryKeepsOnlyTypeAndSort() {
    let filter = CatalogFilter(type: .movie, yearFrom: 1990, genreIds: [1], countryIds: [2], sort: .year)
    let safe = filter.safeDiscoverQuery
    XCTAssertEqual(safe.type, .movie)
    XCTAssertEqual(safe.sort, .year)
    XCTAssertEqual(safe.genreIds, [])
    XCTAssertEqual(safe.countryIds, [])
    XCTAssertNil(safe.year)
  }

  func testSearchSendsOnlyType() {
    XCTAssertEqual(CatalogFilter(type: .tvshow, genreIds: [1]).searchType, .tvshow)
    XCTAssertNil(CatalogFilter(genreIds: [1]).searchType)
  }

  // MARK: - Client-side

  func testApplyFiltersByEveryCriterion() {
    let items = [
      item(id: 1),
      item(id: 2, type: "serial"),
      item(id: 3, year: 1995),
      item(id: 4, genres: [9]),
      item(id: 5, countries: [9]),
      item(id: 6, kp: 5),
      item(id: 7, imdb: nil),
      item(id: 8, quality: 720)
    ]
    let filter = CatalogFilter(type: .movie, yearFrom: 2010, genreIds: [1], countryIds: [1],
                               kinopoiskFrom: 6, imdbFrom: 6, quality: .fullHD)
    XCTAssertEqual(filter.apply(to: items).map(\.id), [1])
  }

  func testQualityFilterLetsUnknownValuesPass() {
    let items = [item(id: 1, quality: 2160), item(id: 2, quality: 1080), item(id: 3, quality: 0), item(id: 4, quality: 3)]
    XCTAssertEqual(CatalogFilter(quality: .uhd).apply(to: items).map(\.id), [1, 3, 4])
  }

  func testApplyPassesSkeletonsAndInactiveFilter() {
    let skeletons = MediaItem.skeletonMock()
    XCTAssertEqual(CatalogFilter(kinopoiskFrom: 9.5).apply(to: skeletons).count, skeletons.count)
    let items = [item(id: 1), item(id: 2, kp: 1)]
    XCTAssertEqual(CatalogFilter().apply(to: items).count, 2)
  }

  func testClientSortIsStable() {
    let items = [item(id: 1, year: 2000, kp: 7), item(id: 2, year: 2020, kp: 9), item(id: 3, year: 2000, kp: 8)]
    XCTAssertEqual(CatalogSort.relevance.sorted(items).map(\.id), [1, 2, 3])
    XCTAssertEqual(CatalogSort.year.sorted(items).map(\.id), [2, 1, 3])
    XCTAssertEqual(CatalogSort.rating.sorted(items).map(\.id), [2, 3, 1])
  }

  // MARK: - Genres

  func testGenreGroupsMergeIdsByTitleAndToggle() throws {
    let genres = try JSONDecoder().decode(GenresResponse.self, from: Data("""
      {"items": [{"id": 1, "title": "Комедия", "type": "movie"}, {"id": 2, "title": "Драма"},
                 {"id": 7, "title": "Комедия ", "type": "serial"}]}
      """.utf8)).items
    let groups = GenreGroup.group(genres)
    XCTAssertEqual(groups, [GenreGroup(title: "Комедия", ids: [1, 7]), GenreGroup(title: "Драма", ids: [2])])
    var filter = CatalogFilter()
    filter.toggle(groups[0])
    XCTAssertEqual(filter.genreIds, [1, 7])
    XCTAssertTrue(filter.contains(groups[0]))
    filter.toggle(groups[0])
    XCTAssertTrue(filter.genreIds.isEmpty)
  }

  // MARK: - Persistence

  func testStoreRoundTrip() throws {
    let suite = "CatalogFilterTests.\(UUID().uuidString)"
    let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let store = CatalogFilterStore(defaults: defaults)
    XCTAssertTrue(store.load().isDefault)

    let filter = CatalogFilter(type: .docuserial, yearFrom: 1980, yearTo: 1989, genreIds: [4, 5], countryIds: [6],
                               kinopoiskFrom: 7.5, kinopoiskTo: 9, imdbFrom: 6, quality: .uhd, sort: .views)
    store.save(filter)
    XCTAssertEqual(store.load(), filter)

    store.save(CatalogFilter())
    XCTAssertNil(defaults.data(forKey: "searchFilter.v1"))

    store.save(filter)
    store.clear()
    XCTAssertTrue(store.load().isDefault)
  }

  func testDecodingToleratesMissingAndUnknownValues() throws {
    let filter = try JSONDecoder().decode(CatalogFilter.self, from: Data("""
      {"type": "unknown", "genreIds": [3], "sort": "nope", "quality": "8k"}
      """.utf8))
    XCTAssertEqual(filter, CatalogFilter(genreIds: [3]))
  }

  // MARK: - Launch arguments

  func testLaunchArguments() {
    var filter = CatalogFilter()
    filter.applyLaunchArguments(["searchType": "serial", "searchYear": "2019-2010", "searchGenre": "комедия",
                                 "searchCountry": "4,5", "searchSort": "rating", "searchMinKP": "7.5",
                                 "searchQuality": "uhd"],
                                genres: [GenreGroup(title: "Комедия", ids: [1, 7])],
                                countries: [])
    XCTAssertEqual(filter, CatalogFilter(type: .serial, yearFrom: 2010, yearTo: 2019, genreIds: [1, 7],
                                         countryIds: [4, 5], kinopoiskFrom: 7.5, quality: .uhd, sort: .rating))
  }

  // MARK: - Countries / pagination

  func testCountriesDecoding() throws {
    let decode = { (json: String) in try JSONDecoder().decode(CountriesResponse.self, from: Data(json.utf8)).items }
    XCTAssertEqual(try decode(#"{"status": 200, "items": [{"id": 1, "title": "США"}, {"id": "2", "title": "Франция"}, {"title": "x"}]}"#),
                   [Country(id: 1, title: "США"), Country(id: 2, title: "Франция")])
    XCTAssertEqual(try decode(#"[{"id": 3, "title": "Италия"}]"#), [Country(id: 3, title: "Италия")])
    XCTAssertEqual(try decode(#"{"status": 200}"#), [])
  }

  func testCountriesRequest() {
    XCTAssertEqual(builder.build(with: CountriesRequest())?.url?.absoluteString, "https://api.example.com/v1/countries")
  }

  func testPaginationTotalItemsIsOptional() throws {
    let with = try JSONDecoder().decode(Pagination.self, from: Data(#"{"total": 5, "current": 1, "perpage": 20, "total_items": 96}"#.utf8))
    XCTAssertEqual(with.totalItems, 96)
    let without = try JSONDecoder().decode(Pagination.self, from: Data(#"{"total": 5, "current": 1, "perpage": 20}"#.utf8))
    XCTAssertNil(without.totalItems)
  }

  // MARK: Discover segments

  func testCriteriaCountIgnoresType() {
    var filter = CatalogFilter(type: .serial)
    XCTAssertEqual(filter.criteriaCount, 0)
    filter.genreIds = [1]
    filter.yearFrom = 2000
    XCTAssertEqual(filter.criteriaCount, 2)
    XCTAssertEqual(filter.activeCount, 3)
    XCTAssertEqual(CatalogFilter(genreIds: [1]).criteriaCount, 1)
  }

  func testNormalizedForBrowsingKeepsTheFeedAndPicksMoviesForAFilterOnAll() {
    XCTAssertEqual(CatalogFilter().normalizedForBrowsing(), CatalogFilter())
    XCTAssertEqual(CatalogFilter(genreIds: [3]).normalizedForBrowsing().type, .movie)
    XCTAssertEqual(CatalogFilter(sort: .rating).normalizedForBrowsing().type, .movie)
    XCTAssertEqual(CatalogFilter(type: .serial, genreIds: [3]).normalizedForBrowsing().type, .serial)
    XCTAssertEqual(CatalogFilter(genreIds: [3]).normalizedForBrowsing().genreIds, [3])
  }

  func testDiscoverOrderListsEveryTypeOnceMoviesFirst() {
    XCTAssertEqual(MediaType.discoverOrder.first, .movie)
    XCTAssertEqual(MediaType.discoverOrder[1], .serial)
    XCTAssertEqual(Set(MediaType.discoverOrder), Set(MediaType.allCases))
    XCTAssertEqual(MediaType.discoverOrder.count, MediaType.allCases.count)
  }
}
