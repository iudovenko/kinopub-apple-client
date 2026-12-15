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
  var size = CGSize(width: 52, height: 78)

  var body: some View {
    // Offline, a medium / big copy of the same poster seen on the title page is better than a blank tile.
    CachedImage(url: URL(string: url).map { ImagePipeline.shared.bestOfflineURL(for: $0) }, pinned: true) { phase in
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
     sizeOnDisk.flatMap { $0 > 0 ? formatBytes($0) : nil }].compactMap { $0 }.joined(separator: ", ")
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
      }
      Spacer(minLength: 0)
    }
    .accessibilityElement(children: .combine)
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

/// "KinoPub uses X · Y free on this device" with a thin bar: ours (white), other data (gray), free (track).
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

/// A download in flight: title + episode, progress with percent, speed / time left, pause / resume, cancel and
/// a readable reason with a retry when it failed.
struct ActiveDownloadRow: View {

  var download: Download<DownloadMeta>
  /// Wi-Fi only is on and the device is on cellular: the transfers are held by the system.
  var isWaitingForWiFi = false
  let onToggle: () -> Void
  let onCancel: () -> Void

  var body: some View {
    HStack(spacing: 14) {
      DownloadPoster(url: download.metadata.imageUrl)
      VStack(alignment: .leading, spacing: 5) {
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
        if download.state != .failed {
          ProgressView(value: Double(download.progress))
            .tint(download.state == .paused || waiting ? Color.secondary : Color.KinoPub.accent)
            .padding(.top, 2)
        }
        statusLine
        if let rateText {
          Text(rateText)
            .font(.caption)
            .monospacedDigit()
            .foregroundStyle(Color.KinoPub.subtitle)
            .lineLimit(1)
        }
      }
      .accessibilityElement(children: .combine)
      Spacer(minLength: 8)
      HStack(spacing: 10) {
        Button(action: onToggle) {
          Image(systemName: toggleIcon)
            .font(.footnote.weight(.bold))
            .frame(width: 40, height: 40)
            .glassEffect(.regular.interactive(), in: Circle())
            .frame(width: 44, height: 44)
            .contentShape(Circle())
        }
        .accessibilityLabel(Text(toggleLabel))
        Button(action: onCancel) {
          Image(systemName: "xmark")
            .font(.footnote.weight(.bold))
            .frame(width: 40, height: 40)
            .glassEffect(.regular.interactive(), in: Circle())
            .frame(width: 44, height: 44)
            .contentShape(Circle())
        }
        .accessibilityLabel(Text("Download_Cancel"))
      }
      .buttonStyle(.borderless)
      .tint(Color.KinoPub.text)
      .foregroundStyle(Color.KinoPub.text)
    }
  }

  private var waiting: Bool {
    isWaitingForWiFi && (download.state == .inProgress || download.state == .queued)
  }

  @ViewBuilder
  private var statusLine: some View {
    if download.state == .failed {
      Label(failureText, systemImage: "exclamationmark.triangle.fill")
        .font(.caption)
        .foregroundStyle(Color.red)
        .lineLimit(2)
    } else if waiting {
      Label {
        Text(joined([String(localized: "Download_WaitingForWiFi"), percentText]))
      } icon: {
        Image(systemName: "wifi.exclamationmark")
      }
      .font(.caption)
      .foregroundStyle(Color.orange)
      .lineLimit(1)
    } else {
      Text(statusText)
        .font(.caption)
        .monospacedDigit()
        .foregroundStyle(Color.KinoPub.subtitle)
        .lineLimit(1)
    }
  }

  private var toggleIcon: String {
    switch download.state {
    case .inProgress, .queued: return "pause.fill"
    case .failed: return "arrow.clockwise"
    default: return "play.fill"
    }
  }

  private var toggleLabel: LocalizedStringKey {
    switch download.state {
    case .inProgress, .queued: return "Download_Pause"
    case .failed: return "Download_Retry"
    default: return "Download_Resume"
    }
  }

  private var percentText: String? {
    guard download.writtenBytes > 0 else { return nil }
    return Double(download.progress).formatted(.percent.precision(.fractionLength(0)))
  }

  private var sizeText: String? {
    guard download.writtenBytes > 0 else { return nil }
    guard download.totalBytes > 0 else { return formatBytes(download.writtenBytes) }
    // The total is an estimate (extrapolated from the finished segments).
    return String(localized: "Download_SizeOf \(formatBytes(download.writtenBytes)) \(formatBytes(download.totalBytes))")
  }

  private var statusText: String {
    switch download.state {
    case .failed:
      return failureText
    case .paused:
      return joined([String(localized: "Download_Paused"), percentText, sizeText])
    case .queued, .inProgress:
      if download.writtenBytes == 0 { return String(localized: "Download_Waiting") }
      return joined([percentText, sizeText])
    }
  }

  /// "2.3 MB/s · ~12 min left" while transferring.
  private var rateText: String? {
    guard download.state == .inProgress, !waiting, let rate = download.bytesPerSecond, rate > 0 else { return nil }
    var parts = [String(localized: "Download_Speed \(formatBytes(Int64(rate)))")]
    if let seconds = download.estimatedTimeRemaining {
      parts.append(String(localized: "Download_RemainingMinutes \(TransferRateEstimator.displayMinutes(seconds))"))
    }
    return parts.joined(separator: " · ")
  }

  private var failureText: String {
    switch download.failureReason {
    case .network: return String(localized: "Download_Failure_Network")
    case .server(let status): return String(localized: "Download_Failure_Server \(status)")
    case .diskFull: return String(localized: "Download_Failure_DiskFull")
    case .fileSystem: return String(localized: "Download_Failure_FileSystem")
    case .playlist: return String(localized: "Download_Failure_Playlist")
    case .incomplete: return String(localized: "Download_Failure_Incomplete")
    case nil: return String(localized: "Download_Failed")
    }
  }

  private func joined(_ parts: [String?]) -> String {
    parts.compactMap { $0 }.joined(separator: " · ")
  }
}
