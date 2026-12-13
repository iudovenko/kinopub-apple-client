//
//  HLSDownloadPlan.swift
//
//  Turns a parsed HLS stream + the user's choice into a "plan": the remote files to fetch and the local
//  playlists (with relative paths) that make the downloaded files playable by AVPlayer from disk.
//

import Foundation

// MARK: - What the UI can offer

/// One quality of a stream (a variant), e.g. 1280x714 -> "720p".
public struct HLSQuality: Hashable, Codable {
  public let width: Int
  public let height: Int
  /// Bits per second, `AVERAGE-BANDWIDTH` when the master provides it, otherwise `BANDWIDTH`.
  public let bandwidth: Int

  /// The marketing name. Kinopub encodes 1920x1072 / 1280x714 / 720x402, so the width decides.
  public var label: String {
    switch width {
    case 3800...: return "2160p"
    case 2500..<3800: return "1440p"
    case 1900..<2500: return "1080p"
    case 1200..<1900: return "720p"
    case 600..<1200: return "480p"
    case 1..<600: return "360p"
    default: return "\(height)p"
    }
  }

  /// Estimated size in bytes of `duration` seconds of this quality.
  public func estimatedBytes(duration: TimeInterval) -> Int64 {
    Int64(Double(bandwidth) / 8 * duration)
  }
}

/// An audio or subtitle rendition the user can pick (by name; names are the same in every variant's group).
public struct HLSTrackInfo: Hashable, Codable {
  public let name: String
  public let language: String?
  public let isDefault: Bool
}

/// Result of `DownloadManager.inspect(masterURL:)`.
public struct HLSStreamInfo: Equatable {
  /// Best first, one entry per height.
  public let qualities: [HLSQuality]
  public let audioTracks: [HLSTrackInfo]
  public let subtitleTracks: [HLSTrackInfo]

  public init(master: HLSMasterPlaylist) {
    var heights = Set<Int>()
    qualities = master.variants
      .map { HLSQuality(width: $0.resolution?.width ?? 0, height: $0.resolution?.height ?? 0,
                        bandwidth: $0.averageBandwidth ?? $0.bandwidth) }
      .sorted { ($0.height, $0.bandwidth) > ($1.height, $1.bandwidth) }
      .filter { heights.insert($0.height).inserted }
    audioTracks = Self.unique(master.audioRenditions.filter { $0.url != nil })
    subtitleTracks = Self.unique(master.subtitleRenditions.filter { $0.url != nil })
  }

  /// The quality closest to `height` (e.g. 720 for the default choice).
  public func quality(closestTo height: Int) -> HLSQuality? {
    qualities.min { abs($0.height - height) < abs($1.height - height) }
  }

  private static func unique(_ renditions: [HLSMasterPlaylist.Rendition]) -> [HLSTrackInfo] {
    var names = Set<String>()
    return renditions.filter { names.insert($0.name).inserted }
      .map { HLSTrackInfo(name: $0.name, language: $0.language, isDefault: $0.isDefault) }
  }
}

/// What the user picked. Stored in the manifest, so it can be re-applied when the playlists are refreshed.
public struct HLSDownloadSelection: Codable, Equatable {
  /// Video height; the closest variant is used.
  public var quality: Int
  /// Audio rendition names. Empty = the default (or the first) audio track.
  public var audioNames: [String]
  public var subtitleNames: [String]

  public init(quality: Int, audioNames: [String] = [], subtitleNames: [String] = []) {
    self.quality = quality
    self.audioNames = audioNames
    self.subtitleNames = subtitleNames
  }
}

// MARK: - Plan

/// A file to fetch. `id` is also its path relative to the download directory, e.g. "video/00042.ts".
public struct HLSRemoteFile: Codable, Equatable {
  public let id: String
  public var url: URL
}

/// Everything needed to perform a download, independent of the transfer itself.
public struct HLSLocalPlan: Equatable {
  public var files: [HLSRemoteFile]
  /// Playlist path relative to the download directory -> playlist text. Always contains `master.m3u8`.
  public var playlists: [String: String]
  public var estimatedBytes: Int64

  public static let masterFilename = "master.m3u8"
}

/// The renditions picked for one variant.
public struct HLSChosenTracks {
  public let variant: HLSMasterPlaylist.Variant
  public let audio: [HLSMasterPlaylist.Rendition]
  public let subtitles: [HLSMasterPlaylist.Rendition]
}

public enum HLSPlanner {

  /// Picks the variant and renditions for `selection`.
  public static func choose(_ selection: HLSDownloadSelection, in master: HLSMasterPlaylist) -> HLSChosenTracks {
    let variant = master.variants.min { lhs, rhs in
      let l = abs((lhs.resolution?.height ?? 0) - selection.quality)
      let r = abs((rhs.resolution?.height ?? 0) - selection.quality)
      return l != r ? l < r : lhs.bandwidth > rhs.bandwidth
    } ?? master.variants[0]

    // Audio: only the variant's own group (group ids differ per quality, e.g. "audio720").
    var audio: [HLSMasterPlaylist.Rendition] = []
    if let group = variant.audioGroup {
      let candidates = unique(master.audioRenditions.filter { $0.groupID == group })
      audio = candidates.filter { selection.audioNames.contains($0.name) }
      if audio.isEmpty, let fallback = candidates.first(where: \.isDefault) ?? candidates.first {
        audio = [fallback]
      }
    }

    // Subtitles: the variant's group, or every subtitle rendition when the variant names none.
    let subtitleCandidates = unique(master.subtitleRenditions.filter {
      $0.url != nil && (variant.subtitlesGroup == nil || $0.groupID == variant.subtitlesGroup)
    })
    let subtitles = subtitleCandidates.filter { selection.subtitleNames.contains($0.name) }
    return HLSChosenTracks(variant: variant, audio: audio, subtitles: subtitles)
  }

  /// Builds the plan from the chosen tracks and their (already fetched) media playlists.
  /// `audioPlaylists` / `subtitlePlaylists` are parallel to `tracks.audio` / `tracks.subtitles`;
  /// `nil` for an audio rendition without URI (muxed into the video, nothing to download).
  public static func makePlan(master: HLSMasterPlaylist,
                              tracks: HLSChosenTracks,
                              video: HLSMediaPlaylist,
                              audioPlaylists: [HLSMediaPlaylist?],
                              subtitlePlaylists: [HLSMediaPlaylist]) -> HLSLocalPlan {
    var files: [HLSRemoteFile] = []
    var playlists: [String: String] = [:]

    func add(_ playlist: HLSMediaPlaylist, directory: String, defaultExtension: String) -> String {
      let (text, trackFiles) = localMediaPlaylist(playlist, directory: directory, defaultExtension: defaultExtension)
      let path = "\(directory)/index.m3u8"
      playlists[path] = text
      files += trackFiles
      return path
    }

    let videoPath = add(video, directory: "video", defaultExtension: "ts")

    var lines = ["#EXTM3U", "#EXT-X-VERSION:\(max(master.version ?? 4, 4))"]
    let audioGroup = tracks.variant.audioGroup ?? "audio"
    // Exactly one DEFAULT=YES: the first chosen default rendition, otherwise the first chosen one.
    let defaultAudioIndex = tracks.audio.firstIndex(where: \.isDefault) ?? 0
    var hasAudioGroup = false
    for (index, rendition) in tracks.audio.enumerated() {
      guard let playlist = audioPlaylists[safe: index] ?? nil else { continue }   // muxed: nothing to list
      let path = add(playlist, directory: "audio_\(index)", defaultExtension: "ts")
      lines.append(mediaLine(type: "AUDIO", group: audioGroup, rendition: rendition,
                             isDefault: index == defaultAudioIndex, uri: path))
      hasAudioGroup = true
    }

    let subtitlesGroup = tracks.variant.subtitlesGroup ?? "subs"
    for (index, rendition) in tracks.subtitles.enumerated() {
      guard let playlist = subtitlePlaylists[safe: index] else { continue }
      let path = add(playlist, directory: "sub_\(index)", defaultExtension: "vtt")
      lines.append(mediaLine(type: "SUBTITLES", group: subtitlesGroup, rendition: rendition, isDefault: false, uri: path))
    }

    var streamInf = tracks.variant.attributes.serialized(excluding: ["AUDIO", "SUBTITLES", "CLOSED-CAPTIONS"])
    if hasAudioGroup { streamInf += ",AUDIO=\"\(audioGroup)\"" }
    if !tracks.subtitles.isEmpty, playlists.keys.contains(where: { $0.hasPrefix("sub_") }) {
      streamInf += ",SUBTITLES=\"\(subtitlesGroup)\""
    }
    lines.append("#EXT-X-STREAM-INF:\(streamInf)")
    lines.append(videoPath)
    playlists[HLSLocalPlan.masterFilename] = lines.joined(separator: "\n") + "\n"

    let bandwidth = tracks.variant.averageBandwidth ?? tracks.variant.bandwidth
    let estimate = Int64(Double(bandwidth) / 8 * video.totalDuration)
    return HLSLocalPlan(files: files, playlists: playlists, estimatedBytes: estimate)
  }

  // MARK: Local media playlists

  /// Rewrites a media playlist with relative file names. Every remote URL is downloaded once (byte ranges
  /// into the same file stay as `EXT-X-BYTERANGE` lines and point at the local copy).
  static func localMediaPlaylist(_ playlist: HLSMediaPlaylist, directory: String,
                                 defaultExtension: String) -> (String, [HLSRemoteFile]) {
    var files: [HLSRemoteFile] = []
    var localNames: [URL: String] = [:]

    func localName(for url: URL, prefix: String = "") -> String {
      if let existing = localNames[url] { return existing }
      let name = prefix + String(format: "%05d", files.count) + "." + fileExtension(of: url, default: defaultExtension)
      localNames[url] = name
      files.append(HLSRemoteFile(id: "\(directory)/\(name)", url: url))
      return name
    }

    let hasMap = playlist.segments.contains { $0.map != nil }
    let hasByteRange = playlist.segments.contains { $0.byteRange != nil }
    let version = max(playlist.version ?? 3, hasMap ? 6 : (hasByteRange ? 4 : 3))
    let longest = Int((playlist.segments.map(\.duration).max() ?? 0).rounded(.up))

    var lines = ["#EXTM3U",
                 "#EXT-X-VERSION:\(version)",
                 "#EXT-X-TARGETDURATION:\(max(playlist.targetDuration ?? 0, longest, 1))",
                 "#EXT-X-MEDIA-SEQUENCE:0",
                 "#EXT-X-PLAYLIST-TYPE:VOD"]
    var currentMap: HLSMediaPlaylist.Map?
    for segment in playlist.segments {
      if segment.discontinuity { lines.append("#EXT-X-DISCONTINUITY") }
      if let map = segment.map, map != currentMap {
        var tag = "#EXT-X-MAP:URI=\"\(localName(for: map.url, prefix: "init_"))\""
        if let range = map.byteRange { tag += ",BYTERANGE=\"\(rangeText(range))\"" }
        lines.append(tag)
        currentMap = map
      }
      lines.append("#EXTINF:\(String(format: "%.3f", segment.duration)),\(segment.title)")
      if let range = segment.byteRange { lines.append("#EXT-X-BYTERANGE:\(rangeText(range))") }
      lines.append(localName(for: segment.url))
    }
    lines.append("#EXT-X-ENDLIST")
    return (lines.joined(separator: "\n") + "\n", files)
  }

  private static func rangeText(_ range: HLSMediaPlaylist.ByteRange) -> String {
    range.offset.map { "\(range.length)@\($0)" } ?? "\(range.length)"
  }

  /// Keeps the original extension (AVFoundation sniffs local segments by it), sanitized.
  static func fileExtension(of url: URL, default fallback: String) -> String {
    let ext = url.pathExtension.lowercased()
    let valid = !ext.isEmpty && ext.count <= 5 && ext.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber) }
    return valid ? ext : fallback
  }

  private static func mediaLine(type: String, group: String, rendition: HLSMasterPlaylist.Rendition,
                                isDefault: Bool, uri: String) -> String {
    func clean(_ value: String) -> String { value.replacingOccurrences(of: "\"", with: "'") }
    var parts = ["TYPE=\(type)", "GROUP-ID=\"\(clean(group))\"", "NAME=\"\(clean(rendition.name))\""]
    if let language = rendition.language { parts.append("LANGUAGE=\"\(clean(language))\"") }
    if let channels = rendition.attributes["CHANNELS"] { parts.append("CHANNELS=\"\(clean(channels))\"") }
    parts.append("DEFAULT=\(isDefault ? "YES" : "NO")")
    parts.append("AUTOSELECT=\(type == "AUDIO" || isDefault ? "YES" : "NO")")
    if type == "SUBTITLES" { parts.append("FORCED=NO") }
    parts.append("URI=\"\(uri)\"")
    return "#EXT-X-MEDIA:" + parts.joined(separator: ",")
  }

  private static func unique(_ renditions: [HLSMasterPlaylist.Rendition]) -> [HLSMasterPlaylist.Rendition] {
    var names = Set<String>()
    return renditions.filter { names.insert($0.name).inserted }
  }
}

extension Array {
  subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}
