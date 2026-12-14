import Foundation

public struct PersonQuery: Hashable, Sendable {
  public enum Role: String, Hashable, Sendable { case actor, director }
  public let name: String
  public let role: Role
  public init(name: String, role: Role) {
    self.name = name
    self.role = role
  }
}

public enum PeopleParser {
  private static let fillers: Set<String> = ["и др.", "и др", "и другие", "etc", "etc.", "..."]

  /// "A, B, и др." → ["A", "B"]: trimmed, no empties or fillers, no duplicates, order kept.
  public static func names(from field: String) -> [String] {
    var seen = Set<String>()
    return field.split(separator: ",")
      .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
      .filter { !$0.isEmpty && !fillers.contains($0.lowercased()) && seen.insert($0.lowercased()).inserted }
  }
}

public enum PersonFilmography {

  /// Titles whose cast / director lists the person as a whole name (not as a substring), newest first,
  /// without duplicates.
  public static func filter(_ items: [MediaItem], for query: PersonQuery) -> [MediaItem] {
    let wanted = query.name.trimmingCharacters(in: .whitespaces).lowercased()
    var seen = Set<Int>()
    return items
      .filter { item in
        let field = query.role == .actor ? item.cast : item.director
        return PeopleParser.names(from: field).contains { $0.lowercased() == wanted }
      }
      .filter { seen.insert($0.id).inserted }
      .sorted { $0.year > $1.year }
  }
}
