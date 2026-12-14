//
//  MediaItemFieldsCard.swift
//  KinoPubAppleClient
//
//  Created by Kirill Kunst on 28.07.2023.
//

import Foundation
import SwiftUI
import KinoPubBackend

/// Details table in a native inset card. Rows without a value are hidden.
struct MediaItemFieldsCard: View {

  var mediaItem: MediaItem
  var isSkeleton: Bool
  /// Label column width; grows with Dynamic Type.
  @ScaledMetric(relativeTo: .callout) private var labelWidth: CGFloat = 150
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize

  private var rows: [(key: String, value: String)] {
    [("MediaItem_Title", mediaItem.originalTitle),
     ("MediaItem_Year", mediaItem.year > 0 ? "\(mediaItem.year)" : ""),
     ("MediaItem_Duration", mediaItem.runtimeSummary ?? ""),
     ("MediaItem_Country", mediaItem.countries.compactMap { $0.title }.joined(separator: ", ")),
     ("MediaItem_Genre", mediaItem.genres.compactMap { $0.title ?? "" }.joined(separator: ", ")),
     ("MediaItem_Voice", mediaItem.voice ?? ""),
     ("MediaItem_Director", mediaItem.director),
     ("MediaItem_Cast", mediaItem.cast)]
      .filter { !$0.1.trimmingCharacters(in: .whitespaces).isEmpty }
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text("MediaItem_Info")
        .font(.title2.weight(.bold))
        .accessibilityAddTraits(.isHeader)
        .foregroundStyle(Color.KinoPub.text)
        .skeleton(enabled: isSkeleton, size: CGSize(width: 200, height: 28))

      VStack(spacing: 0) {
        ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
          if index > 0 { Divider().padding(.leading, 16) }
          // Accessibility sizes: label above the value instead of a column that would eat the width.
          let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 16))
          layout {
            Text(NSLocalizedString(row.key, comment: ""))
              .foregroundStyle(Color.KinoPub.subtitle)
              .frame(width: dynamicTypeSize.isAccessibilitySize ? nil : labelWidth, alignment: .leading)
            Text(row.value)
              .foregroundStyle(Color.KinoPub.text)
              .multilineTextAlignment(.leading)
              .frame(maxWidth: .infinity, alignment: .leading)
          }
          .font(.callout)
          .padding(.horizontal, 16)
          .padding(.vertical, 12)
          .skeleton(enabled: isSkeleton, size: CGSize(width: 300, height: 20))
        }
      }
      .background(Color.KinoPub.selectionBackground, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
  }
}

struct MediaItemFieldsCard_Previews: PreviewProvider {
  struct Preview: View {
    var body: some View {
      MediaItemFieldsCard(mediaItem: MediaItem.mock(), isSkeleton: false)
        .padding()
    }
  }

  static var previews: some View {
    Preview()
  }
}
