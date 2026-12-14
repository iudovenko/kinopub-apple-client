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

  private func personRole(for key: String) -> PersonQuery.Role? {
    switch key {
    case "MediaItem_Director": return .director
    case "MediaItem_Cast": return .actor
    default: return nil
    }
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
            if let role = personRole(for: row.key), !isSkeleton {
              PeoplePills(names: PeopleParser.names(from: row.value), role: role)
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
              Text(row.value)
                .foregroundStyle(Color.KinoPub.text)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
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

/// Names as tappable pills; a long cast shows the first few and a "more" pill.
private struct PeoplePills: View {
  let names: [String]
  let role: PersonQuery.Role
  @State private var expanded = false
  private let collapsedCount = 8

  var body: some View {
    let visible = expanded ? names : Array(names.prefix(collapsedCount))
    ChipFlow(spacing: 8) {
      ForEach(visible, id: \.self) { name in
        NavigationLink(value: AppRoute.person(PersonQuery(name: name, role: role))) {
          Text(name)
            .font(.subheadline)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(Color.KinoPub.accent.opacity(0.15), in: Capsule())
            .foregroundStyle(Color.KinoPub.text)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("title.person")
      }
      if names.count > collapsedCount {
        Button { withAnimation { expanded.toggle() } } label: {
          Group {
            if expanded { Text("Person_Less") } else { Text("Person_More \(names.count - collapsedCount)") }
          }
          .font(.subheadline)
          .padding(.horizontal, 12)
          .padding(.vertical, 6)
          .foregroundStyle(Color.KinoPub.subtitle)
        }
        .buttonStyle(.plain)
      }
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
