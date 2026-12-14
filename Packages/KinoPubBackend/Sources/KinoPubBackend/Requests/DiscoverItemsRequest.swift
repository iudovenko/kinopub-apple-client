//
//  DiscoverItemsRequest.swift
//  KinoPubBackend
//

import Foundation

/// `GET /v1/items`: server-side filtered catalog (type, title, genre, country, year, sort).
public struct DiscoverItemsRequest: Endpoint {

  private let type: MediaType?
  private let title: String?
  private let genreIds: [Int]
  private let countryIds: [Int]
  /// `1999` or `1990-1999`.
  private let year: String?
  private let sort: String?
  private let page: Int?
  private let perPage: Int?
  /// Exact person name as in the item's cast / director field (the server matches Russian names only).
  private let actor: String?
  private let director: String?

  public init(type: MediaType? = nil,
              title: String? = nil,
              genreIds: [Int] = [],
              countryIds: [Int] = [],
              year: String? = nil,
              sort: String? = nil,
              page: Int? = nil,
              perPage: Int? = nil,
              actor: String? = nil,
              director: String? = nil) {
    self.actor = actor
    self.director = director
    self.type = type
    self.title = title
    self.genreIds = genreIds
    self.countryIds = countryIds
    self.year = year
    self.sort = sort
    self.page = page
    self.perPage = perPage
  }

  public var path: String { "/v1/items" }
  public var method: String { "GET" }

  public var parameters: [String: Any]? {
    var params = [String: Any]()
    if let type { params["type"] = type.rawValue }
    if let title, title.count >= 3 { params["title"] = title }
    if !genreIds.isEmpty { params["genre"] = genreIds.map(String.init).joined(separator: ",") }
    if !countryIds.isEmpty { params["country"] = countryIds.map(String.init).joined(separator: ",") }
    if let year { params["year"] = year }
    if let sort { params["sort"] = sort }
    if let page { params["page"] = "\(page)" }
    if let perPage { params["perpage"] = "\(perPage)" }
    if let actor { params["actor"] = actor }
    if let director { params["director"] = director }
    return params
  }

  public var headers: [String: String]? { nil }
  public var forceSendAsGetParams: Bool { false }
}
