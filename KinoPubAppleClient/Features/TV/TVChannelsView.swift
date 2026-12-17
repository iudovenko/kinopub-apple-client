//
//  TVChannelsView.swift
//  KinoPubAppleClient
//

import SwiftUI
import KinoPubBackend
import KinoPubUI

struct TVChannelsView: View {

  @State private var modelHolder: LazyModel<TVChannelsModel>
  private var model: TVChannelsModel { modelHolder.value }
  @State private var playing: TVChannel?
  @Environment(NetworkMonitor.self) private var network: NetworkMonitor

  init(model: @autoclosure @escaping () -> TVChannelsModel) {
    _modelHolder = State(wrappedValue: LazyModel(model))
  }

  var body: some View {
    @Bindable var model = model
    NavigationStack {
      Group {
        switch model.phase {
        case .loading:
          ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
        case .failed:
          ErrorStateView(message: network.isOnline ? "Error_Server" : "Error_Offline") { Task { await model.load() } }
            .accessibilityIdentifier("tv.error")
        case .loaded:
          if model.all.isEmpty {
            ContentUnavailableView("TV_Empty", systemImage: "tv").accessibilityIdentifier("tv.empty")
          } else if model.visibleChannels.isEmpty {
            ContentUnavailableView.search(text: model.query)
          } else {
            grid
          }
        }
      }
      .navigationTitle("Tab_TV")
      .searchable(text: $model.query, prompt: Text("TV_SearchPrompt"))
      .refreshable { await model.load() }
      .onReceive(NotificationCenter.default.publisher(for: .networkRestored)) { _ in Task { await model.load() } }
    }
    .task { await model.load() }
    #if os(iOS) || os(tvOS)
    .fullScreenCover(item: $playing) { channel in LivePlayerView(channel: channel) }
    #else
    .sheet(item: $playing) { channel in LivePlayerView(channel: channel) }
    #endif
  }

  private var grid: some View {
    ScrollView {
      LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 14)], spacing: 14) {
        ForEach(model.visibleChannels) { channel in
          Button { playing = channel } label: { cell(channel) }
            .buttonStyle(.plain)
            .accessibilityLabel(channel.title)
            .accessibilityIdentifier("tv.channel")
        }
      }
      .padding(16)
      .accessibilityIdentifier("tv.grid")
    }
  }

  private func cell(_ channel: TVChannel) -> some View {
    VStack(spacing: 10) {
      AsyncImage(url: channel.logoURL) { image in
        image.resizable().scaledToFit()
      } placeholder: {
        Image(systemName: "tv").font(.largeTitle).foregroundStyle(.secondary)
      }
      .frame(height: 70)
      Text(channel.title)
        .font(.subheadline.weight(.semibold))
        .lineLimit(2)
        .multilineTextAlignment(.center)
    }
    .padding(12)
    .frame(maxWidth: .infinity, minHeight: 140)
    .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 18))
  }
}
