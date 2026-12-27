//
//  AudioVoice.swift
//  KinoPubAppleClient
//
//  One audio track of a stream, told apart from the others: AVFoundation's `displayName` is only the language, so five
//  Russian dubs are five times «Русский». The stream's own name («02. Многоголосый (RUS)») is in the option's metadata,
//  the studio in the API. (After the fork by Vladimir Anisimov.)
//

import AVFoundation
import Foundation
import KinoPubBackend

struct AudioVoice {
  /// The stream's own name.
  let name: String
  /// Language tag as the stream gives it («rus»).
  let language: String?
  let descriptor: AudioTrackDescriptor?

  /// In the order of the group's options.
  static func voices(of group: AVMediaSelectionGroup, descriptors: [AudioTrackDescriptor]) async -> [AudioVoice] {
    var voices: [AudioVoice] = []
    for (index, option) in group.options.enumerated() {
      let titles = AVMetadataItem.metadataItems(from: option.commonMetadata, withKey: AVMetadataKey.commonKeyTitle, keySpace: .common)
      let title = try? await titles.first?.load(.stringValue)
      let name = title ?? option.displayName
      voices.append(AudioVoice(name: name,
                               language: option.extendedLanguageTag ?? option.locale?.identifier,
                               descriptor: AudioTrackLabel.match(renditionName: name, position: index,
                                                                 of: group.options.count, in: descriptors)))
    }
    return voices
  }

  /// As the menu lists them: «LostFilm · Многоголосый». Tracks that would read the same also say their channels, then
  /// their number.
  static func titles(_ voices: [AudioVoice]) -> [String] {
    func repeats(_ titles: [String], _ index: Int) -> Bool {
      voices.indices.contains { $0 != index && titles[$0] == titles[index] && voices[$0].language == voices[index].language }
    }
    let names = voices.map(\.title)
    let detailed = voices.indices.map { index -> String in
      guard repeats(names, index),
            let layout = voices[index].descriptor.flatMap({ AudioTrackLabel.channelLayout($0.channels) }) else {
        return names[index]
      }
      return names[index] + " · " + layout
    }
    return voices.indices.map { repeats(detailed, $0) ? "\(detailed[$0]) · \($0 + 1)" : detailed[$0] }
  }

  private var title: String {
    guard let voice = descriptor.flatMap(AudioTrackLabel.voice) else { return AudioTrackLabel.bareName(name) }
    return [voice, AudioTrackLabel.format(name)].compactMap { $0 }.joined(separator: " · ")
  }
}
