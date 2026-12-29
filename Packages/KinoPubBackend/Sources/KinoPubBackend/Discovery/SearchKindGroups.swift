//
//  SearchKindGroups.swift
//  KinoPubBackend
//
//  Search results by kind (docs/specs/tvos-1.3.md §11): «Всё · Сериалы 3 · Фильмы 12 · Другое 2». Movies and series
//  come from their own requests (their `totalItems` give the counts), the rest is picked out of the answer about
//  everything; the kind of the best match goes first, empty kinds are left out.
//

import Foundation

public struct SearchKindGroups: Equatable {
  public enum Kind: String, CaseIterable, Sendable {
    case movie, serial, other

    /// What to ask the server for; `other` is picked out of the answer about every kind.
    public var type: MediaType? {
      switch self {
      case .movie: .movie
      case .serial: .serial
      case .other: nil
      }
    }

    public init(_ item: MediaItem) {
      switch MediaType(rawValue: item.type) {
      case .movie: self = .movie
      case .serial: self = .serial
      default: self = .other
      }
    }
  }

  public struct Group: Equatable, Identifiable {
    public let kind: Kind
    /// The first page of the kind.
    public let items: [MediaItem]
    /// How many the server found (at least the items here).
    public let total: Int
    public var id: Kind { kind }

    public static func == (lhs: Group, rhs: Group) -> Bool {
      lhs.kind == rhs.kind && lhs.total == rhs.total && lhs.items.map(\.id) == rhs.items.map(\.id)
    }
  }

  /// Non-empty kinds, the best match's first.
  public let groups: [Group]

  public var isEmpty: Bool { groups.isEmpty }

  public func group(_ kind: Kind) -> Group? { groups.first { $0.kind == kind } }

  /// - Parameters:
  ///   - all: the answer about every kind, in the server's order (the best match first).
  ///   - movies, series: the answers about one kind; nil (failed) falls back to what `all` has of it.
  public init(all: [MediaItem], movies: ItemsPage?, series: ItemsPage?) {
    func make(_ kind: Kind, _ page: ItemsPage?) -> Group {
      let items = page?.items ?? all.filter { Kind($0) == kind }
      return Group(kind: kind, items: items, total: max(page?.pagination?.totalItems ?? 0, items.count))
    }
    let made = [make(.movie, movies), make(.serial, series), make(.other, nil)].filter { !$0.items.isEmpty }
    let best = all.first.map(Kind.init)
    groups = made.filter { $0.kind == best } + made.filter { $0.kind != best }
  }
}
