//
//  Hyphenation.swift
//
//  SwiftUI's Text breaks a word too long for its line anywhere, without a hyphen («Рождественск / ая»). Soft
//  hyphens at the language's hyphenation points let it break as «Рождествен- / ская» instead.
//

import Foundation

public enum Hyphenation {

  private static let softHyphen: Character = "\u{00AD}"

  /// `text` with soft hyphens in words of `minLength` letters or more (Russian rules, English for Latin words).
  public static func soft(_ text: String, minLength: Int = 8) -> String {
    guard text.count >= minLength else { return text }
    var result = ""
    var word = ""
    func flush() {
      result += word.count >= minLength ? hyphenate(word) : word
      word = ""
    }
    for character in text {
      if character.isLetter { word.append(character) } else { flush(); result.append(character) }
    }
    flush()
    return result
  }

  private static func hyphenate(_ word: String) -> String {
    let isLatin = word.unicodeScalars.allSatisfy { $0.isASCII }
    let locale = Locale(identifier: isLatin ? "en_US" : "ru_RU") as CFLocale
    guard CFStringIsHyphenationAvailableForLocale(locale) else { return word }
    let string = word as NSString
    var points: [Int] = []
    var index = string.length
    while index > 0 {
      let location = CFStringGetHyphenationLocationBeforeIndex(string as CFString, index, CFRange(location: 0, length: string.length),
                                                              0, locale, nil)
      guard location != kCFNotFound, location > 1, location < string.length - 1 else { break }
      points.append(location)
      index = location
    }
    guard !points.isEmpty else { return word }
    var output = word
    for point in points.sorted(by: >) {
      let at = output.index(output.startIndex, offsetBy: point)
      output.insert(softHyphen, at: at)
    }
    return output
  }
}
