//
//  HLSPlanLoader.swift
//
//  Fetches the playlists of a stream (plain data requests, not the background session) and builds the plan.
//

import Foundation

public enum DownloadError: Error, Equatable {
  case httpStatus(Int)
  case invalidPlaylist
}

struct HLSPlanLoader {
  let session: URLSession

  func inspect(masterURL: URL) async throws -> HLSStreamInfo {
    let (text, base) = try await fetchText(masterURL)
    return HLSStreamInfo(master: try HLSPlaylist.parseMaster(text, baseURL: base))
  }

  func makePlan(masterURL: URL, selection: HLSDownloadSelection) async throws -> HLSLocalPlan {
    let (masterText, masterBase) = try await fetchText(masterURL)
    let master = try HLSPlaylist.parseMaster(masterText, baseURL: masterBase)
    let tracks = HLSPlanner.choose(selection, in: master)

    let (videoText, videoBase) = try await fetchText(tracks.variant.url)
    let video = try HLSPlaylist.parseMedia(videoText, baseURL: videoBase)

    var audio: [HLSMediaPlaylist?] = []
    for rendition in tracks.audio {
      guard let url = rendition.url else { audio.append(nil); continue }
      let (text, base) = try await fetchText(url)
      audio.append(try HLSPlaylist.parseMedia(text, baseURL: base))
    }

    var subtitles: [HLSMediaPlaylist] = []
    for rendition in tracks.subtitles {
      guard let url = rendition.url else { continue }
      let (text, base) = try await fetchText(url)
      if let playlist = try? HLSPlaylist.parseMedia(text, baseURL: base) {
        subtitles.append(playlist)
      } else {
        // Some servers point straight at a .vtt file: wrap it into a one-segment playlist.
        subtitles.append(HLSMediaPlaylist(version: 3, targetDuration: nil,
                                          segments: [.init(url: url, duration: video.totalDuration, title: "",
                                                           byteRange: nil, map: nil, discontinuity: false)],
                                          hasEndList: true))
      }
    }
    return HLSPlanner.makePlan(master: master, tracks: tracks, video: video,
                               audioPlaylists: audio, subtitlePlaylists: subtitles)
  }

  /// GETs a playlist; returns its text and the final URL (after redirects) to resolve relative URIs against.
  func fetchText(_ url: URL) async throws -> (String, URL) {
    let (data, response) = try await session.data(from: url)
    let status = (response as? HTTPURLResponse)?.statusCode ?? 200
    guard (200..<300).contains(status) else { throw DownloadError.httpStatus(status) }
    guard let text = String(data: data, encoding: .utf8) else { throw DownloadError.invalidPlaylist }
    return (text, response.url ?? url)
  }
}
