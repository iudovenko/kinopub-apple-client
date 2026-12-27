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
  @Environment(\.chromeMetrics) private var metrics
  @Environment(\.screenInset) private var screenInset

  init(model: @autoclosure @escaping () -> TVChannelsModel) {
    _modelHolder = State(wrappedValue: LazyModel(model))
  }

  var body: some View {
    @Bindable var model = model
    NavigationStack {
      Group {
        switch model.phase {
        case .loading where metrics.showsArtHeaders:
          page { placeholders }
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
      .listSearchable(text: $model.query, prompt: Text("TV_SearchPrompt"))
      .hidesNavigationBar(!metrics.tabRootShowsTitle)
      .pageRefreshable { await model.load() }
      .measuresPage()
      .background { if metrics.showsArtHeaders { PageBackground() } }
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
    page {
        ForEach(model.visibleChannels) { channel in
          Button { playing = channel } label: { cell(channel) }
            .cardButtonStyle()
            .accessibilityLabel(channel.title)
            .accessibilityIdentifier("tv.channel")
        }
    }
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("tv.grid")
  }

  /// While the channels load: blank tiles where they will be.
  private var placeholders: some View {
    ForEach(0..<12, id: \.self) { _ in
      RoundedRectangle(cornerRadius: 18, style: .continuous)
        .fill(Color.white.opacity(0.08))
        .frame(minHeight: metrics.tileHeight.map { $0 + 30 } ?? 140)
        .accessibilityHidden(true)
    }
  }

  private func page(@ViewBuilder _ tiles: () -> some View) -> some View {
    let tiles = tiles()
    let isWall = metrics.showsWalls
    let minimum = metrics.isFocusDriven ? metrics.tileWidth ?? 150 : (metrics.tileWidth ?? 174) - 24
    // A channel's logo is no frame to open the page with: the big name alone.
    return WallPage(title: Text("Tab_TV"), hasArt: false) {
      EmptyView()
    } content: {
      LazyVGrid(columns: [GridItem(.adaptive(minimum: minimum), spacing: isWall ? metrics.cardSpacing : 14)],
                spacing: isWall ? metrics.cardSpacing : 14) {
        tiles
      }
      .padding(.horizontal, isWall ? screenInset : 16)
      .padding(.vertical, isWall ? metrics.cardFocusRoom : 16)
    }
  }

  private func cell(_ channel: TVChannel) -> some View {
    VStack(spacing: 10) {
      AsyncImage(url: channel.logoURL) { image in
        image.resizable().scaledToFit()
      } placeholder: {
        Image(systemName: "tv").font(.largeTitle).foregroundStyle(.secondary)
      }
      .frame(height: metrics.tileHeight.map { $0 * 0.6 } ?? 70)
      Text(channel.title)
        .font(metrics.chipTextSize.map { .system(size: $0, weight: .semibold) } ?? .subheadline.weight(.semibold))
        .lineLimit(2)
        .multilineTextAlignment(.center)
    }
    .padding(12)
    .frame(maxWidth: .infinity, minHeight: metrics.tileHeight.map { $0 + 30 } ?? 140)
    .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 18))
    .artworkLift(cornerRadius: 18)
  }
}
