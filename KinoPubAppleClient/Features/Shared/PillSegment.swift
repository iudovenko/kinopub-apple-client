//
//  PillSegment.swift
//  KinoPubAppleClient
//
//  The app's compact segment for a page's own switch («Популярные | Свежие | Горячие», «Все | Фильмы | Сериалы»):
//  each segment as wide as its label, the picked one a white pill, on one grey track. Never stretched across the
//  page (a system segmented picker filled the whole width of an iPad).
//

import SwiftUI
import KinoPubUI

struct PillSegment<Value: Hashable>: View {
  struct Option {
    let value: Value
    let title: LocalizedStringKey
    /// Appended to `identifierPrefix`: the segment's accessibility identifier.
    let identifier: String
  }

  @Binding var selected: Value
  let options: [Option]
  /// «shelfList.sort.» gives «shelfList.sort.hot».
  let identifierPrefix: String
  /// A TV takes the kind chips' sizes and their focus.
  @Environment(\.chromeMetrics) private var metrics

  var body: some View {
    HStack(spacing: 2) {
      ForEach(options, id: \.value) { option in
        let isSelected = option.value == selected
        Button { withAnimation(.snappy) { selected = option.value } } label: {
          Text(option.title)
            .font(.system(size: metrics.chipTextSize ?? 14, weight: .semibold))
            .lineLimit(1)
            .fixedSize()
            .foregroundStyle(isSelected ? Color.black : Color.KinoPub.text)
            .padding(.horizontal, metrics.chipPadding ?? 12)
            .frame(height: metrics.chipHeight ?? 30)
            .background { if isSelected { Capsule().fill(Color.white) } }
            .contentShape(Capsule())
        }
        .chipButtonStyle()
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier(identifierPrefix + option.identifier)
      }
    }
    .padding(3)
    .background(Color(white: 118 / 255).opacity(0.24), in: Capsule())
    .sensoryFeedback(.selection, trigger: selected)
    .fixedSize()
  }
}
