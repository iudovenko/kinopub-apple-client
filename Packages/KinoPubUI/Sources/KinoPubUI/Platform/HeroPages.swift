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
