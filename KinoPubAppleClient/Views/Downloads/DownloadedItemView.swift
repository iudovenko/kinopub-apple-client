//
//  DownloadedItemView.swift
//  KinoPubAppleClient
//

import Foundation
import SwiftUI
import KinoPubBackend
import KinoPubKit
import KinoPubUI

private struct DownloadPoster: View {
  let url: String

  var body: some View {
    AsyncImage(url: URL(string: url)) { image in
      image.resizable()
        .renderingMode(.original)
        .posterStyle(size: .small, orientation: .vertical)
    } placeholder: {
      Color.KinoPub.skeleton
        .frame(width: PosterStyle.Size.small.width,
               height: PosterStyle.Size.small.height)
    }
    .cornerRadius(8)
  }
}

/// A finished download.
struct DownloadedItemView: View {

  let mediaItem: DownloadMeta
  var sizeOnDisk: Int64?

  var body: some View {
    HStack(spacing: 12) {
      DownloadPoster(url: mediaItem.imageUrl)
      VStack(alignment: .leading, spacing: 4) {
        Text(mediaItem.localizedTitle)
          .lineLimit(2)
          .font(.subheadline.weight(.semibold))
          .foregroundStyle(Color.KinoPub.text)
        // The localized and original titles are often identical (series episodes) - do not repeat them.
        if mediaItem.originalTitle != mediaItem.localizedTitle {
          Text(mediaItem.originalTitle)
            .lineLimit(1)
            .font(.caption)
            .foregroundStyle(Color.KinoPub.subtitle)
        }
        if let sizeOnDisk, sizeOnDisk > 0 {
          Text(ByteCountFormatter.string(fromByteCount: sizeOnDisk, countStyle: .file))
            .font(.caption)
            .foregroundStyle(Color.KinoPub.subtitle)
        }
      }
      Spacer(minLength: 0)
    }
    .padding(.vertical, 6)
  }
}

/// A download in flight: progress, size, pause / resume, cancel and a retry when it failed.
struct ActiveDownloadRow: View {

  @ObservedObject var download: Download<DownloadMeta>
  let onToggle: () -> Void
  let onCancel: () -> Void

  var body: some View {
    HStack(spacing: 12) {
      DownloadPoster(url: download.metadata.imageUrl)
      VStack(alignment: .leading, spacing: 6) {
        Text(download.metadata.localizedTitle)
          .lineLimit(2)
          .font(.subheadline.weight(.semibold))
          .foregroundStyle(Color.KinoPub.text)
        if download.state != .failed {
          ProgressView(value: Double(download.progress))
            .tint(Color.KinoPub.accent)
            .accessibilityLabel(Text(download.metadata.localizedTitle))
            .accessibilityValue(Text(Double(download.progress).formatted(.percent.precision(.fractionLength(0)))))
        }
        Text(statusText)
          .font(.caption)
          .foregroundStyle(download.state == .failed ? Color.red : Color.KinoPub.subtitle)
          .lineLimit(1)
      }
      Spacer(minLength: 8)
      HStack(spacing: 4) {
        Button(action: onToggle) {
          Image(systemName: toggleIcon)
            .font(.title2)
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
        }
        .tint(Color.KinoPub.accent)
        .accessibilityLabel(Text(toggleLabel))
        Button(action: onCancel) {
          Image(systemName: "xmark.circle")
            .font(.title2)
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
        }
        .tint(.secondary)
        .accessibilityLabel(Text("Download_Cancel"))
      }
      .buttonStyle(.borderless)
    }
    .padding(.vertical, 6)
  }

  private var toggleIcon: String {
    switch download.state {
    case .inProgress, .queued: return "pause.circle.fill"
    case .failed: return "arrow.clockwise.circle.fill"
    default: return "play.circle.fill"
    }
  }

  private var toggleLabel: LocalizedStringKey {
    switch download.state {
    case .inProgress, .queued: return "Download_Pause"
    case .failed: return "Download_Retry"
    default: return "Download_Resume"
    }
  }

  private var statusText: String {
    switch download.state {
    case .failed:
      return String(localized: "Download_Failed")
    case .paused:
      return String(localized: "Download_Paused") + sizeSuffix
    case .queued, .inProgress:
      if download.writtenBytes == 0 { return String(localized: "Download_Waiting") }
      return download.totalBytes > 0 ? sizeText : Self.format(download.writtenBytes)
    }
  }

  private var sizeText: String {
    // The total is an estimate (extrapolated from the finished segments).
    "\(Self.format(download.writtenBytes)) / ≈\(Self.format(download.totalBytes)) · \(Int(download.progress * 100))%"
  }

  private var sizeSuffix: String {
    download.totalBytes > 0 ? " · " + sizeText : ""
  }

  private static func format(_ bytes: Int64) -> String {
    ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
  }
}
