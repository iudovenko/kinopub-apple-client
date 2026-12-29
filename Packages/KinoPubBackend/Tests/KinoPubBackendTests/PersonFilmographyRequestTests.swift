import XCTest
@testable import KinoPubBackend

/// A cast / director chip asks the server for the person by exact name (`/v1/items?actor=` / `director=`) and keeps
/// only the titles that list that whole name. No real account: a stub session answers.
final class PersonFilmographyRequestTests: XCTestCase {

  private final class Session: URLSessionProtocol, @unchecked Sendable {
    var queries: [[String: String]] = []
    func data(for request: URLRequest) async throws -> (Data, URLResponse) {
      let items = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?.queryItems ?? []
      queries.append(Dictionary(items.map { ($0.name, $0.value ?? "") }, uniquingKeysWith: { $1 }))
      let found = [
        MediaItem.fixture(id: 1, title: "Пацаны", year: 2019, type: "serial", poster: "", imdb: nil, views: 0,
                          cast: "Карл Урбан, Джек Куэйд", director: "Эрик Крипке"),
        // The server's match is loose: a longer name with the same start is not the person.
        MediaItem.fixture(id: 2, title: "Другое", year: 2020, type: "movie", poster: "", imdb: nil, views: 0,
                          cast: "Карл Урбанов", director: "Эрик Крипкен"),
        MediaItem.fixture(id: 3, title: "Звёздный путь", year: 2009, type: "movie", poster: "", imdb: nil, views: 0,
                          cast: "Крис Пайн, Карл Урбан", director: "Дж. Дж. Абрамс"),
      ]
      let json = found.map { String(data: try! JSONEncoder().encode($0), encoding: .utf8)! }.joined(separator: ",")
      let body = #"{"status":200,"items":[\#(json)],"pagination":{"total":1,"current":1,"perpage":40}}"#
      return (Data(body.utf8), HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
    }
  }

  func testActorChipAsksByExactNameAndKeepsWholeNameMatches() async throws {
    let session = Session()
    let service = VideoContentServiceImpl(apiClient: APIClient(baseUrl: "https://example.com", session: session))
    let items = try await service.fetchFilmography(PersonQuery(name: "Карл Урбан", role: .actor))
    XCTAssertEqual(session.queries.first?["actor"], "Карл Урбан")
    XCTAssertNil(session.queries.first?["director"])
    XCTAssertNil(session.queries.first?["title"], "Not a title search")
    XCTAssertEqual(items.map(\.id), [1, 3], "Newest first, «Карл Урбанов» left out")
  }

  func testDirectorChipAsksByDirector() async throws {
    let session = Session()
    let service = VideoContentServiceImpl(apiClient: APIClient(baseUrl: "https://example.com", session: session))
    let items = try await service.fetchFilmography(PersonQuery(name: "Эрик Крипке", role: .director))
    XCTAssertEqual(session.queries.first?["director"], "Эрик Крипке")
    XCTAssertNil(session.queries.first?["actor"])
    XCTAssertEqual(items.map(\.id), [1])
  }
}
