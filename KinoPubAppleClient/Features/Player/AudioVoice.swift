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
import KinoPubPlayer
import KinoPubUI

struct AudioVoice {
  /// The stream's own name.
  let name: String
  /// Language tag as the stream gives it («rus»).
  let language: String?
  let descriptor: AudioTrackDescriptor?
  /// How the descriptor was found («number», «position», «name»), for the journal.
  var matchLevel: String? = nil

  /// What the matcher compares with a remembered choice.
  var candidate: MediaSelectionCandidate {
    MediaSelectionCandidate(language: language, name: name, studio: descriptor?.authorTitle, studioId: descriptor?.authorId,
                            kind: descriptor?.typeTitle, kindId: descriptor?.typeId)
  }

  /// What is remembered when a person picks it.
  var choice: MediaSelectionChoice {
    MediaSelectionChoice(language: language, name: name, studio: descriptor?.authorTitle, studioId: descriptor?.authorId,
                         kind: descriptor?.typeTitle, kindId: descriptor?.typeId)
  }

  /// In the order of the group's options.
  static func voices(of group: AVMediaSelectionGroup, descriptors: [AudioTrackDescriptor]) async -> [AudioVoice] {
    var voices: [AudioVoice] = []
    for (index, option) in group.options.enumerated() {
      let titles = AVMetadataItem.metadataItems(from: option.commonMetadata, withKey: AVMetadataKey.commonKeyTitle, keySpace: .common)
      let title = try? await titles.first?.load(.stringValue)
      let name = title ?? option.displayName
      let total = group.options.count
      voices.append(AudioVoice(name: name,
                               language: option.extendedLanguageTag ?? option.locale?.identifier,
                               descriptor: AudioTrackLabel.match(renditionName: name, position: index, of: total, in: descriptors),
                               matchLevel: AudioTrackLabel.matchLevel(renditionName: name, position: index, of: total, in: descriptors)))
    }
    return voices
  }

  /// As the menu lists them: «LostFilm · Многоголосый» under «Русский». Tracks that would read the same also say their
  /// channels, then their number.
  static func tracks(_ voices: [AudioVoice]) -> [PlayerAudioTrack] {
    let names = titles(voices)
    return voices.indices.map { PlayerAudioTrack(id: $0, title: names[$0], language: voices[$0].languageName) }
  }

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

  /// One line per track for the journal: «"02. Многоголосый (RUS)" rus → number LostFilm · Многоголосый».
  static func journalLine(_ voices: [AudioVoice], apiCount: Int) -> String {
    let tracks = voices.map { voice in
      let found = voice.descriptor.map { AudioTrackLabel.voice($0) ?? "#\($0.index)" } ?? "-"
      return "\"\(voice.name)\" \(voice.language ?? "-") → \(voice.matchLevel ?? "none") \(found)"
    }
    return "audio \(voices.count) options, \(apiCount) in API: " + tracks.joined(separator: "; ")
  }

  private var title: String {
    if let descriptor {
      if let voice = AudioTrackLabel.voice(descriptor) {
        return [voice, AudioTrackLabel.format(name)].compactMap { $0 }.joined(separator: " · ")
      }
      // The original: no language in the API and nobody who voiced it.
      if descriptor.lang.isEmpty { return String(localized: "Player_Settings_Audio_Original") }
    }
    return AudioTrackLabel.bareName(name)
  }

  /// «Русский»: the heading the track stands under.
  private var languageName: String {
    guard let language, let name = Locale.current.localizedString(forIdentifier: language), !name.isEmpty else {
      return language?.uppercased() ?? String(localized: "Player_Settings_Audio_Original")
    }
    return name.prefix(1).uppercased() + name.dropFirst()
  }
}
