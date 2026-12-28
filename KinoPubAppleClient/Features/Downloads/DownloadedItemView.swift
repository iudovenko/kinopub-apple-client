//
//  DownloadedItemView.swift
//  KinoPubAppleClient
//

import Foundation
import SwiftUI
import KinoPubBackend
import KinoPubKit
import KinoPubUI

/// Poster of a download. `pinned` keeps the image in permanent storage the first time it is shown (normally while
/// the download is running), so the Downloads tab still shows it offline.
private struct DownloadPoster: View {
  let url: String
  @Environment(\.chromeMetrics) private var metrics
  @Environment(NetworkMonitor.self) private var network
  private var size: CGSize { metrics.showsArtHeaders ? CGSize(width: 60, height: 90) : CGSize(width: 52, height: 78) }

  var body: some View {
    // Offline, a medium / big copy of the same poster seen on the title page is better than a blank tile.
    CachedImage(url: source, pinned: true) { phase in
      if let image = phase.image {
        image.resizable()
          .renderingMode(.original)
          .scaledToFill()
      } else {
        Color.KinoPub.skeleton
          .overlay {
            if case .failure = phase {
              Image(systemName: "film")
                .foregroundStyle(.secondary)
            }
          }
      }
    }
    .frame(width: size.width, height: size.height)
    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    .accessibilityHidden(true)
  }

  private var source: URL? {
    metrics.showsArtHeaders ? DownloadArt.url(url, isOnline: network.isOnline)
      : URL(string: url).map { ImagePipeline.shared.bestOfflineURL(for: $0) }
  }
}

/// A download remembers the small cover (165 points wide): the big one of the same picture is shown instead, offline
/// whichever is on the device.
enum DownloadArt {
  static func url(_ string: String, isOnline: Bool) -> URL? {
    guard let url = URL(string: string) else { return nil }
    let big = PosterURLVariants.biggest(of: url)
    return isOnline ? big : ImagePipeline.shared.bestOfflineURL(for: big)
  }
}

private func formatBytes(_ bytes: Int64) -> String {
  ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
}

/// A finished movie, or the only downloaded episode of a show.
struct DownloadedItemView: View {

  let mediaItem: DownloadMeta
  var sizeOnDisk: Int64?

  var body: some View {
    HStack(spacing: 14) {
      DownloadPoster(url: mediaItem.imageUrl)
      VStack(alignment: .leading, spacing: 3) {
        Text(mediaItem.groupTitle)
          .lineLimit(2)
          .font(.headline)
          .foregroundStyle(Color.KinoPub.text)
        // «Фильм · 2,1 ГБ» or «С2 · Э4 · 600 МБ».
        Text(summary)
          .lineLimit(2)
          .font(.subheadline)
          .foregroundStyle(Color.KinoPub.subtitle)
          .accessibilityLabel(spokenSummary)
          .trailingRatings(mediaItem.ratings, style: .inline, size: 13, textFirst: true)
      }
      Spacer(minLength: 0)
      Image(systemName: "chevron.right")
        .font(.footnote.weight(.semibold))
        .foregroundStyle(Color.KinoPub.subtitle)
        .accessibilityHidden(true)
    }
    .accessibilityElement(children: .combine)
  }
}

extension DownloadedItemView {
  private var summary: String {
    [mediaItem.episodeLabel() ?? String(localized: "MediaType_One_movie").capitalized(with: .current),
     sizeOnDisk.flatMap { $0 > 0 ? formatBytes($0) : nil }].compactMap { $0 }.joined(separator: " · ")
  }

  private var spokenSummary: String {
    [mediaItem.episodeLabel(spoken: true) ?? String(localized: "MediaType_One_movie"),
     sizeOnDisk.flatMap { $0 > 0 ? formatBytes($0) : nil }, mediaItem.ratings.spokenText()]
      .compactMap { $0 }.joined(separator: ", ")
  }
}

/// The collapsed row of a show: poster, title, "3 episodes · 600 MB".
struct DownloadedShowRow: View {

  let group: DownloadShowGroup<DownloadMeta>

  var body: some View {
    HStack(spacing: 14) {
      DownloadPoster(url: group.episodes.first?.metadata.imageUrl ?? "")
      VStack(alignment: .leading, spacing: 3) {
        Text(group.title)
          .lineLimit(2)
          .font(.headline)
          .foregroundStyle(Color.KinoPub.text)
        Text(summary)
          .font(.subheadline)
          .foregroundStyle(Color.KinoPub.subtitle)
          .accessibilityLabel(Text(verbatim: [summary, ratings.spokenText()].compactMap { $0 }.joined(separator: ", ")))
          .trailingRatings(ratings, style: .inline, size: 13, textFirst: true)
      }
      Spacer(minLength: 0)
    }
    .accessibilityElement(children: .combine)
  }

  /// Stored with the episodes when they were downloaded (the first one that has them).
  private var ratings: TitleRatings {
    group.episodes.lazy.map(\.metadata.ratings).first { !$0.isEmpty } ?? TitleRatings(kinopoisk: nil, imdb: nil)
  }

  private var summary: String {
    var parts = [String(localized: "Downloads_EpisodesCount \(group.episodes.count)")]
    if group.totalBytes > 0 { parts.append(formatBytes(group.totalBytes)) }
    return parts.joined(separator: " · ")
  }
}

/// An episode inside an expanded show.
struct DownloadedEpisodeRow: View {

  let item: DownloadedFileInfo<DownloadMeta>
  let includeSeason: Bool

  var body: some View {
    HStack(spacing: 12) {
      Image(systemName: "play.fill")
        .font(.footnote)
        .foregroundStyle(Color.KinoPub.text)
        .frame(width: 28, height: 28)
        .background(Color.white.opacity(0.1), in: Circle())
        .accessibilityHidden(true)
      Text(item.metadata.episodeLabel(includeSeason: includeSeason) ?? item.metadata.localizedTitle)
        .lineLimit(2)
        .font(.subheadline)
        .foregroundStyle(Color.KinoPub.text)
        .accessibilityLabel(item.metadata.episodeLabel(includeSeason: includeSeason, spoken: true) ?? item.metadata.localizedTitle)
      Spacer(minLength: 8)
      if let size = item.sizeOnDisk, size > 0 {
        Text(formatBytes(size))
          .font(.caption)
          .foregroundStyle(Color.KinoPub.subtitle)
      }
    }
    .frame(minHeight: 44)
    .accessibilityElement(children: .combine)
  }
}

/// "KinoWatch uses X · Y free on this device" with a thin bar: ours (white), other data (gray), free (track).
struct DownloadsStorageHeader: View {

  let summary: DownloadStorageSummary

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      // As in the mockup: the bar, then the words beside it (under it when narrow).
      ViewThatFits(in: .horizontal) {
        HStack(spacing: 12) {
          bar.frame(width: 260)
          captionText.lineLimit(1)
        }
        VStack(alignment: .leading, spacing: 8) {
          captionText
          bar
        }
      }
      if summary.isLowOnSpace {
        Label("Downloads_LowSpace", systemImage: "exclamationmark.triangle.fill")
          .font(.caption.weight(.semibold))
          .foregroundStyle(Color.orange)
      }
    }
    .accessibilityElement(children: .combine)
  }

  private var captionText: some View {
    Text(caption)
      .font(.footnote)
      .foregroundStyle(summary.isLowOnSpace ? Color.orange : Color.KinoPub.subtitle)
  }

  @ViewBuilder
  private var bar: some View {
      if let app = summary.appFraction, let other = summary.otherFraction {
        GeometryReader { proxy in
          HStack(spacing: 0) {
            Rectangle().fill(Color.white)
              .frame(width: proxy.size.width * app)
            Rectangle().fill(Color.secondary.opacity(0.45))
              .frame(width: proxy.size.width * other)
            Spacer(minLength: 0)
          }
          .frame(width: proxy.size.width, height: proxy.size.height)
          .background(Color.KinoPub.fill)
          .clipShape(Capsule())
        }
        .frame(height: 6)
        .accessibilityHidden(true)
      }
  }

  private var caption: String {
    guard let available = summary.availableBytes else {
      return String(localized: "Downloads_Used \(formatBytes(summary.appBytes))")
    }
    return String(localized: "Downloads_StorageUsage \(formatBytes(summary.appBytes)) \(formatBytes(available))")
  }
}

/// What a row of an unfinished download shows: taken from a live `Download`, or made by the design fixtures.
struct ActiveDownloadInfo: Identifiable {
  typealias State = Download<DownloadMeta>.State
  typealias FailureReason = Download<DownloadMeta>.FailureReason

  let id: String
  let metadata: DownloadMeta
  let state: State
  let progress: Double
  let writtenBytes: Int64
  let totalBytes: Int64
  let bytesPerSecond: Double?
  let timeRemaining: TimeInterval?
  let failureReason: FailureReason?

  init(_ download: Download<DownloadMeta>) {
    id = download.id
    metadata = download.metadata
    state = download.state
    progress = Double(download.progress)
    writtenBytes = download.writtenBytes
    totalBytes = download.totalBytes
    bytesPerSecond = download.bytesPerSecond
    timeRemaining = download.estimatedTimeRemaining
    failureReason = download.failureReason
  }

  init(id: String, metadata: DownloadMeta, state: State, progress: Double, writtenBytes: Int64, totalBytes: Int64,
       bytesPerSecond: Double? = nil, timeRemaining: TimeInterval? = nil, failureReason: FailureReason? = nil) {
    self.id = id
    self.metadata = metadata
    self.state = state
    self.progress = progress
    self.writtenBytes = writtenBytes
    self.totalBytes = totalBytes
    self.bytesPerSecond = bytesPerSecond
    self.timeRemaining = timeRemaining
    self.failureReason = failureReason
  }
}

/// A download in flight, as on the designer's board: title + episode, a bar (white running, dimmer paused, red
/// failed; green on a Mac), one status line, and the actions the state allows — pause / resume, «Повторить» after a failure,
/// only ✕ while queued.
struct ActiveDownloadRow: View {

  var download: ActiveDownloadInfo
  /// Wi-Fi only is on and the device is on cellular: the transfers are held by the system.
  var isWaitingForWiFi = false
  let onToggle: () -> Void
  let onCancel: () -> Void
  /// «Скачать сейчас» on a row waiting for Wi-Fi: this one goes over cellular.
  var onDownloadNow: () -> Void = {}
  @Environment(\.chromeMetrics) private var metrics

  var body: some View {
    if metrics.showsArtHeaders { listRow } else { boardRow }
  }

  /// iPhone and iPad, as in the system's own lists: the cover, three lines, and one round button with the progress around
  /// it. «Отменить» is a swipe or a long press.
  private var listRow: some View {
    HStack(spacing: 14) {
      DownloadPoster(url: download.metadata.imageUrl)
      VStack(alignment: .leading, spacing: 3) {
        Text(download.metadata.groupTitle)
          .font(.headline)
          .foregroundStyle(Color.KinoPub.text)
          .lineLimit(2)
        if let episode = download.metadata.episodeLabel() {
          Text(episode)
            .font(.subheadline)
            .foregroundStyle(Color.KinoPub.subtitle)
            .lineLimit(1)
            .accessibilityLabel(download.metadata.episodeLabel(spoken: true) ?? episode)
        }
        statusLine
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .accessibilityElement(children: .combine)
      ringButton
    }
    .contextMenu {
      if waiting { Button(action: onDownloadNow) { Label("Download_Now", systemImage: "arrow.down.circle") } }
      Button(role: .destructive, action: onCancel) { Label("Download_Cancel", systemImage: "xmark") }
    }
  }

  private var ringButton: some View {
    let isFailed = download.state == .failed
    let icon = isFailed ? "arrow.clockwise" : (waiting ? "arrow.down" : toggleIcon)
    return Button(action: waiting ? onDownloadNow : onToggle) {
      Image(systemName: icon)
        .font(.system(size: 13, weight: .bold))
        .contentTransition(.symbolEffect(.replace))
        .foregroundStyle(isFailed ? barColor : Color.KinoPub.text)
        .frame(width: 34, height: 34)
        .background {
          Circle().stroke(Color.white.opacity(0.18), lineWidth: 3)
          Circle().trim(from: 0, to: min(max(download.progress, 0), 1))
            .stroke(barColor, style: StrokeStyle(lineWidth: 3, lineCap: .round))
            .rotationEffect(.degrees(-90))
            .animation(.linear(duration: 0.3), value: download.progress)
        }
        .frame(width: 44, height: 44)
        .contentShape(Circle())
    }
    .buttonStyle(.borderless)
    .accessibilityLabel(Text(isFailed ? "Download_Retry" : (waiting ? "Download_Now" : toggleLabel)))
    .accessibilityValue(Text(download.progress, format: .percent.precision(.fractionLength(0))))
    .accessibilityIdentifier(isFailed ? "download.retry" : (waiting ? "download.now" : "download.toggle"))
  }

  /// A Mac: every action has a button of its own, the progress is a line.
  private var boardRow: some View {
    HStack(spacing: 14) {
      DownloadPoster(url: download.metadata.imageUrl)
      VStack(alignment: .leading, spacing: 6) {
        // «Пацаны  С2 · Э5 · Шторм» on one line.
        HStack(alignment: .firstTextBaseline, spacing: 8) {
          Text(download.metadata.groupTitle)
            .lineLimit(1)
            .font(.headline)
            .foregroundStyle(Color.KinoPub.text)
          if let episode = download.metadata.episodeLabel() {
            Text(episode)
              .lineLimit(1)
              .font(.subheadline)
              .foregroundStyle(Color.KinoPub.subtitle)
              .accessibilityLabel(download.metadata.episodeLabel(spoken: true) ?? episode)
          }
        }
        progressBar
        statusLine
      }
      .accessibilityElement(children: .combine)
      Spacer(minLength: 8)
      HStack(spacing: 10) {
        if download.state == .failed {
          Button(action: onToggle) {
            Label("Download_Retry", systemImage: "arrow.clockwise")
              .font(.subheadline.weight(.semibold))
              .padding(.horizontal, 14)
              .frame(height: 40)
              .glassEffect(.regular.interactive(), in: Capsule())
              .contentShape(Capsule())
          }
          .accessibilityIdentifier("download.retry")
        } else if waiting {
          Button(action: onDownloadNow) {
            Text("Download_Now")
              .font(.subheadline.weight(.semibold))
              .padding(.horizontal, 14)
              .frame(height: 40)
              .glassEffect(.regular.interactive(), in: Capsule())
              .contentShape(Capsule())
          }
          .accessibilityIdentifier("download.now")
        } else if !isQueued {
          circleButton(icon: toggleIcon, label: toggleLabel, action: onToggle)
        }
        circleButton(icon: "xmark", label: "Download_Cancel", action: onCancel)
      }
      .buttonStyle(.borderless)
      .tint(Color.KinoPub.text)
      .foregroundStyle(Color.KinoPub.text)
    }
  }

  private func circleButton(icon: String, label: LocalizedStringKey, action: @escaping () -> Void) -> some View {
    Button(action: action) {
      Image(systemName: icon)
        .font(.footnote.weight(.bold))
        .frame(width: 40, height: 40)
        .glassEffect(.regular.interactive(), in: Circle())
        .frame(width: 44, height: 44)
        .contentShape(Circle())
    }
    .accessibilityLabel(Text(label))
  }

  /// Waiting for its turn: nothing written yet.
  private var isQueued: Bool {
    (download.state == .queued || download.state == .inProgress) && download.writtenBytes == 0 && !waiting
  }

  private var waiting: Bool {
    isWaitingForWiFi && (download.state == .inProgress || download.state == .queued)
  }

  private var barColor: Color {
    switch download.state {
    case .failed: return Color(red: 1, green: 105 / 255, blue: 97 / 255)
    case .paused: return Color.white.opacity(0.45)
    default: return waiting ? Color.white.opacity(0.45) : metrics.markTint
    }
  }

  private var progressBar: some View {
    GeometryReader { proxy in
      ZStack(alignment: .leading) {
        Capsule().fill(Color.white.opacity(0.12))
        Capsule().fill(barColor).frame(width: proxy.size.width * min(max(download.progress, 0), 1))
      }
    }
    .frame(height: 4)
    .padding(.top, 2)
    .accessibilityHidden(true)
  }

  @ViewBuilder
  private var statusLine: some View {
    if download.state == .failed {
      Label(failureText, systemImage: "exclamationmark.triangle")
        .foregroundStyle(Color(red: 1, green: 105 / 255, blue: 97 / 255))
        .statusStyle(lines: metrics.showsArtHeaders ? 2 : 1)
    } else if waiting {
      Label(joined([String(localized: "Download_WaitingForWiFi"), totalText]), systemImage: "wifi")
        .foregroundStyle(Color.KinoPub.subtitle)
        .statusStyle(lines: metrics.showsArtHeaders ? 2 : 1)
    } else if isQueued {
      Label(joined([String(localized: "Download_Waiting"), totalText]), systemImage: "clock")
        .foregroundStyle(Color.KinoPub.subtitle)
        .statusStyle(lines: metrics.showsArtHeaders ? 2 : 1)
    } else {
      Text(statusText)
        .monospacedDigit()
        .foregroundStyle(Color.KinoPub.subtitle)
        .statusStyle(lines: metrics.showsArtHeaders ? 2 : 1)
    }
  }

  private var toggleIcon: String {
    download.state == .paused ? "play.fill" : "pause.fill"
  }

  private var toggleLabel: LocalizedStringKey {
    download.state == .paused ? "Download_Resume" : "Download_Pause"
  }

  private var totalText: String? {
    download.totalBytes > 0 ? formatBytes(download.totalBytes) : nil
  }

  private var sizeText: String? {
    guard download.writtenBytes > 0 else { return nil }
    guard download.totalBytes > 0 else { return formatBytes(download.writtenBytes) }
    // The total is an estimate (extrapolated from the finished segments).
    return String(localized: "Download_SizeOf \(formatBytes(download.writtenBytes)) \(formatBytes(download.totalBytes))")
  }

  /// «1,2 из 2,3 ГБ · 8,4 МБ/с · осталось ≈ 2 мин» running, «На паузе · 310 МБ из 1,1 ГБ» paused.
  private var statusText: String {
    if download.state == .paused {
      return joined([String(localized: "Download_Paused"), sizeText])
    }
    var parts = [sizeText]
    if let rate = download.bytesPerSecond, rate > 0 {
      parts.append(String(localized: "Download_Speed \(formatBytes(Int64(rate)))"))
      if let seconds = download.timeRemaining {
        parts.append(String(localized: "Download_RemainingMinutes \(TransferRateEstimator.displayMinutes(seconds))"))
      }
    }
    return joined(parts)
  }

  private var failureText: String {
    switch download.failureReason {
    case .network: return String(localized: "Download_FailureShort_Network")
    case .server: return String(localized: "Download_FailureShort_Server")
    case .diskFull: return String(localized: "Download_FailureShort_DiskFull")
    case .fileSystem: return String(localized: "Download_FailureShort_FileSystem")
    case .playlist: return String(localized: "Download_FailureShort_Playlist")
    case .incomplete: return String(localized: "Download_FailureShort_Incomplete")
    case nil: return String(localized: "Download_FailureShort_Unknown")
    }
  }

  private func joined(_ parts: [String?]) -> String {
    parts.compactMap { $0 }.joined(separator: " · ")
  }
}

private extension View {
  func statusStyle(lines: Int) -> some View {
    font(.caption).lineLimit(lines).labelStyle(StatusLabelStyle())
  }
}

/// The icon right beside the words: a list would give it a column of its own.
private struct StatusLabelStyle: LabelStyle {
  func makeBody(configuration: LabelStyleConfiguration) -> some View {
    HStack(alignment: .firstTextBaseline, spacing: 5) {
      configuration.icon
      configuration.title
    }
  }
}
