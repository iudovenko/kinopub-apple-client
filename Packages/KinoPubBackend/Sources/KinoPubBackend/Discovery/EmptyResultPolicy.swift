import Foundation

/// When an empty answer is a sign of a sick server and not a real "nothing found".
/// A flaky backend answers with empty lists; screens must then offer Retry instead of "nothing found".
public enum EmptyResultPolicy {

  /// First page of the catalog, nothing typed, and the server was asked only for a type and a sort
  /// (no genre, country or year): such a list can not be empty.
  public static func isSuspicious(itemsEmpty: Bool, page: Int?, query: DiscoverQuery?, searchText: String?) -> Bool {
    guard itemsEmpty, (page ?? 1) == 1 else { return false }
    if let text = searchText?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty { return false }
    guard let query else { return true }
    return query.genreIds.isEmpty && query.countryIds.isEmpty && query.year == nil
  }

  /// The list of all collections, first page, without a title search.
  public static func isSuspiciousCollections(itemsEmpty: Bool, page: Int?, title: String?) -> Bool {
    guard itemsEmpty, (page ?? 1) == 1 else { return false }
    return (title ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
  }

  /// A shelf answer that is empty while a good one is known is a failure, not an update.
  public static func shelfShouldKeepOld(newIsEmpty: Bool) -> Bool { newIsEmpty }
}
