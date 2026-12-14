//
//  TVChannelsModel.swift
//  KinoPubAppleClient
//

import Foundation
import KinoPubBackend
import KinoPubLogging
import OSLog

@MainActor
@Observable
final class TVChannelsModel {

  enum Phase { case loading, loaded, failed }

  private let content: VideoContentService
  private(set) var phase: Phase = .loading
  private(set) var all: [TVChannel] = []
  var query = ""

  init(content: VideoContentService) {
    self.content = content
  }

  var visibleChannels: [TVChannel] { TVChannelList.filter(all, query: query) }

  func load() async {
    if all.isEmpty { phase = .loading }
    do {
      all = TVChannelList.playable(try await content.fetchTVChannels())
      phase = .loaded
    } catch is CancellationError {
      return
    } catch {
      Logger.app.error("TV channels failed: \(error.localizedDescription, privacy: .public)")
      if all.isEmpty { phase = .failed }
    }
  }
}
