//
//  HeroPages.swift
//  KinoPubUI
//
//  Which titles a TV's Home hero turns through (docs/specs/tvos-1.3.md §3). Pure and generic: the app's «Продолжить»
//  items stay in the app, and `swift test` covers the choice.
//

import Foundation

public enum HeroPages {
  /// One page: a title being watched, or one of «Сейчас смотрят».
  public enum Page<Resume, Hot> {
    case resume(Resume)
    case hot(Hot)
  }

  /// The titles being watched, at most `limit`. With none: «Сейчас смотрят» with wide art (at most `limit`), or the
  /// first of them alone when none has one; but nothing while the titles being watched may still come
  /// (`resumePending`), or the banners would change under the remote.
  public static func make<Resume, Hot>(resume: [Resume], hot: [Hot], hasWideArt: (Hot) -> Bool,
                                       resumePending: Bool, limit: Int = 8) -> [Page<Resume, Hot>] {
    if !resume.isEmpty { return resume.prefix(limit).map { .resume($0) } }
    guard !resumePending else { return [] }
    let wide = hot.filter(hasWideArt)
    return (wide.isEmpty ? Array(hot.prefix(1)) : Array(wide.prefix(limit))).map { .hot($0) }
  }
}

/// Which of a list's titles a TV's Обзор shows as banners over the shelf of the same list («Новинки»), and so which
/// the shelf leaves out: a title is in one or the other, never both (docs/specs/tvos-1.3-ux.md). Pure and generic.
public enum BannerPicks {
  /// Titles with wide art, the recent ones first (`isRecent`: this year or last; «Новинки» are new on the server,
  /// old titles among them), at most `limit`, and never so many that the shelf keeps fewer than `shelfKeeps`
  /// (a short list still gets one banner).
  public static func pick<Item>(_ items: [Item], hasWideArt: (Item) -> Bool, isRecent: (Item) -> Bool,
                                limit: Int = 8, shelfKeeps: Int = 4) -> [Item] {
    let wide = items.filter(hasWideArt)
    let ordered = wide.filter(isRecent) + wide.filter { !isRecent($0) }
    let room = max(1, min(limit, items.count - shelfKeeps))
    return Array(ordered.prefix(room))
  }

  /// The shelf under the banners: the list without the titles they show, in the list's order.
  public static func rest<Item, ID: Hashable>(_ items: [Item], without banners: [Item], id: (Item) -> ID) -> [Item] {
    let shown = Set(banners.map(id))
    return items.filter { !shown.contains(id($0)) }
  }
}
