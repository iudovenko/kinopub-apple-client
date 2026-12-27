//
//  EpisodesDownloadSheet.swift
//  KinoPubAppleClient
//

import SwiftUI
import KinoPubBackend
import KinoPubKit
import KinoPubUI

/// Download options for a movie or for several episodes at once: quality, audio tracks and subtitles come from
/// the HLS master playlist (read once, the same for every episode), plus the episode multi-select for series.
struct EpisodesDownloadSheet: View {

  @Environment(\.dismiss) private var dismiss
  @Environment(\.chromeMetrics) private var metrics

  let mediaItem: MediaItem
  /// Episodes of a series, or the movie as a single item.
  let items: [DownloadableMediaItem]
  let isDownloaded: (DownloadableMediaItem) -> Bool
  let inspect: (DownloadableMediaItem) async throws -> HLSStreamInfo
  let onConfirm: ([DownloadableMediaItem], HLSDownloadSelection) -> Void
  /// Ids of episodes to tick when the sheet opens (e.g. "Download" from an episode's context menu).
  var preselected: Set<String> = []

  @State private var selected = Set<String>()
  @State private var info: HLSStreamInfo?
  @State private var loadFailed = false
  /// Chosen video height.
  @State private var quality = 0
  @State private var audio = Set<String>()
  @State private var subtitles = Set<String>()

  private var seasons: [Season] { mediaItem.seasons ?? [] }
  private var isSeries: Bool { !seasons.isEmpty }

  /// Audio tracks the API lists for the first episode / video; the stream's own names are cryptic.
  private var audioDescriptors: [AudioTrackDescriptor] {
    if let video = mediaItem.videos?.first { return video.audios.map(AudioTrackDescriptor.init) }
    if let episode = seasons.sorted(by: { $0.number < $1.number }).first?.episodes.min(by: { $0.number < $1.number }) {
      return episode.audios.map(AudioTrackDescriptor.init)
    }
    return []
  }

  /// «Многоголосый · Дохалов (rus, 5.1)» when the stream track can be matched to an API track, else the stream name.
  private func audioLabel(for track: HLSTrackInfo, at position: Int, of total: Int) -> String {
    guard let match = AudioTrackLabel.match(renditionName: track.name, position: position, of: total, in: audioDescriptors) else {
      return track.name
    }
    let text = AudioTrackLabel.text(match)
    return text.isEmpty ? track.name : text
  }

  private func items(in season: Season) -> [DownloadableMediaItem] {
    items.filter { $0.watchingMetadata.season == season.number }
  }

  var body: some View {
    NavigationStack {
      List {
        optionSections
        if isSeries {
          ForEach(seasons) { season in
            Section {
              ForEach(items(in: season)) { item in
                row(item)
              }
            } header: {
              HStack {
                Text("Download_Season \(season.number)")
                Spacer()
                Button(allSelected(in: season) ? "Download_SelectNone" : "Download_SelectAll") {
                  toggle(season: season)
                }
                .font(.footnote.weight(.semibold))
                .textCase(nil)
              }
            }
          }
        }
      }
      .navigationTitle("Download")
      .inlineNavigationTitle()
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("Cancel") { dismiss() }
        }
      }
      .safeAreaInset(edge: .bottom) {
        confirmButton
      }
    }
    .task { await loadOptions() }
    .presentationDetents([.large])
  }

  /// Floats over the list as a glass capsule on an iPhone and an iPad; a Mac keeps it on a bar.
  @ViewBuilder
  private var confirmButton: some View {
    let button = Button {
      confirm()
    } label: {
      Text(confirmTitle)
        .font(.headline)
        .foregroundStyle(canConfirm || !metrics.showsArtHeaders ? Color.black : Color.KinoPub.subtitle)
        .frame(maxWidth: .infinity)
    }
    .controlSize(.large)
    .tint(Color.white)
    .disabled(!canConfirm)
    if metrics.showsArtHeaders {
      button
        .buttonStyle(.glassProminent)
        .buttonBorderShape(.capsule)
        .frame(maxWidth: 420)
        .padding(.horizontal, 24)
        .padding(.vertical, 8)
    } else {
      button
        .buttonStyle(.borderedProminent)
        .padding()
        .barBackground()
    }
  }

  // MARK: - Options

  @ViewBuilder
  private var optionSections: some View {
    if let info {
      Section {
        Picker("Download_Quality", selection: $quality) {
          ForEach(info.qualities, id: \.height) { Text($0.label).tag($0.height) }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
      } header: {
        Text("Download_Quality")
      } footer: {
        if let estimate = estimatedSize {
          Text("Download_Estimate \(estimate)")
        } else {
          Text("Download_QualityHint")
        }
      }

      if !info.audioTracks.isEmpty {
        Section {
          ForEach(Array(info.audioTracks.enumerated()), id: \.element.name) { position, track in
            checkRow(audioLabel(for: track, at: position, of: info.audioTracks.count), isOn: audio.contains(track.name)) {
              // At least one audio track must stay selected.
              if audio.contains(track.name) { if audio.count > 1 { audio.remove(track.name) } } else { audio.insert(track.name) }
            }
            .accessibilityIdentifier("download.audioRow")
          }
        } header: {
          Text("Download_Audio")
        } footer: {
          Text("Download_AudioHint")
        }
      }

      if !info.subtitleTracks.isEmpty {
        Section("Download_Subtitles") {
          ForEach(info.subtitleTracks, id: \.name) { track in
            checkRow(track.name, isOn: subtitles.contains(track.name)) {
              if subtitles.contains(track.name) { subtitles.remove(track.name) } else { subtitles.insert(track.name) }
            }
          }
        }
      }
    } else if loadFailed {
      Section {
        VStack(alignment: .leading, spacing: 8) {
          Text("Download_OptionsFailed")
            .foregroundStyle(.secondary)
          Button("Download_Retry") { Task { await loadOptions() } }
        }
      }
    } else {
      Section {
        HStack(spacing: 12) {
          ProgressView()
          Text("Download_LoadingOptions")
            .foregroundStyle(.secondary)
        }
      }
    }
  }

  private func checkRow(_ title: String, isOn: Bool, action: @escaping () -> Void) -> some View {
    Button(action: action) {
      HStack(spacing: 12) {
        Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
          .font(.title3)
          .foregroundStyle(isOn ? metrics.markTint : Color.secondary)
        Text(title)
          .foregroundStyle(Color.KinoPub.text)
        Spacer(minLength: 0)
      }
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .accessibilityAddTraits(isOn ? .isSelected : [])
  }

  /// Reads the stream options from the first episode still to download; picks 720p and the default audio.
  private func loadOptions() async {
    guard info == nil, let item = items.first(where: { !isDownloaded($0) }) ?? items.first else { return }
    loadFailed = false
    if !isSeries, !isDownloaded(item) { selected = [item.id] }
    if isSeries, selected.isEmpty {
      selected = Set(items.filter { preselected.contains($0.id) && !isDownloaded($0) }.map(\.id))
    }
    do {
      let info = try await inspect(item)
      quality = info.quality(closestTo: DownloadQualityPreference.storedHeight())?.height ?? 0
      let preferred = info.audioTracks.first(where: \.isDefault)
        ?? info.audioTracks.first { $0.language?.lowercased().hasPrefix("ru") == true }
        ?? info.audioTracks.first
      audio = Set([preferred?.name].compactMap { $0 })
      self.info = info
    } catch {
      loadFailed = true
    }
  }

  /// BANDWIDTH * duration of the selected items, plus ~192 kbit/s for every extra audio track.
  private var estimatedSize: String? {
    guard let selectedQuality = info?.qualities.first(where: { $0.height == quality }) else { return nil }
    let duration = items.filter { selected.contains($0.id) }.reduce(0.0) { $0 + duration(of: $1) }
    guard duration > 0 else { return nil }
    let bytes = selectedQuality.estimatedBytes(duration: duration) + Int64(Double(max(audio.count - 1, 0)) * 24_000 * duration)
    return ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
  }

  private func duration(of item: DownloadableMediaItem) -> TimeInterval {
    isSeries ? TimeInterval(episode(for: item)?.duration ?? 0) : mediaItem.duration.total
  }

  /// Episodes picked, options loaded and, when the stream has separate audio tracks, at least one of them.
  private var canConfirm: Bool {
    guard let info, !selected.isEmpty else { return false }
    return info.audioTracks.isEmpty || !audio.isEmpty
  }

  private var confirmTitle: LocalizedStringKey {
    if !isSeries { return "Download" }
    return selected.isEmpty ? "Download_PickEpisodes" : "Download_Start \(selected.count)"
  }

  // MARK: - Episodes

  private func row(_ item: DownloadableMediaItem) -> some View {
    let downloaded = isDownloaded(item)
    let isOn = selected.contains(item.id)
    let episode = episode(for: item)
    return Button {
      if isOn { selected.remove(item.id) } else { selected.insert(item.id) }
    } label: {
      HStack(spacing: 12) {
        Image(systemName: downloaded || isOn ? "checkmark.circle.fill" : "circle")
          .font(.title3)
          .foregroundStyle(downloaded ? Color.secondary : (isOn ? metrics.markTint : Color.secondary))
        VStack(alignment: .leading, spacing: 2) {
          Text("\(episode?.number ?? 0). \(episode?.fixedTitle ?? item.name)")
            .foregroundStyle(Color.KinoPub.text)
            .lineLimit(1)
          if downloaded {
            Text("Download_AlreadyHave")
              .font(.caption)
              .foregroundStyle(.secondary)
          } else if let minutes = episode.map({ $0.duration / 60 }), minutes > 0 {
            Text("Download_Minutes \(minutes)")
              .font(.caption)
              .foregroundStyle(.secondary)
          }
        }
        Spacer()
      }
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .disabled(downloaded)
    .accessibilityAddTraits(isOn ? .isSelected : [])
  }

  private func episode(for item: DownloadableMediaItem) -> Episode? {
    seasons.first(where: { $0.number == item.watchingMetadata.season })?
      .episodes.first(where: { $0.number == item.watchingMetadata.video })
  }

  private func selectable(in season: Season) -> [DownloadableMediaItem] {
    items(in: season).filter { !isDownloaded($0) }
  }

  private func allSelected(in season: Season) -> Bool {
    let ids = selectable(in: season).map(\.id)
    return !ids.isEmpty && ids.allSatisfy(selected.contains)
  }

  private func toggle(season: Season) {
    let ids = selectable(in: season).map(\.id)
    if allSelected(in: season) { ids.forEach { selected.remove($0) } } else { ids.forEach { selected.insert($0) } }
  }

  private func confirm() {
    let chosen = items.filter { selected.contains($0.id) && !isDownloaded($0) }
    // Keep the master's order of the tracks.
    let selection = HLSDownloadSelection(quality: quality,
                                         audioNames: (info?.audioTracks ?? []).map(\.name).filter(audio.contains),
                                         subtitleNames: (info?.subtitleTracks ?? []).map(\.name).filter(subtitles.contains))
    onConfirm(chosen, selection)
    dismiss()
  }
}
