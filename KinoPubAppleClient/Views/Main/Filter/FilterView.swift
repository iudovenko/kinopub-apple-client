//
//  FilterView.swift
//  KinoPubAppleClient
//
//  Created by Kirill Kunst on 22.07.2023.
//

import Foundation
import SwiftUI
import KinoPubBackend
import KinoPubUI

/// Filter sheet: decade shortcuts + exact years, genre chips and minimum Kinopoisk / IMDb scores. Changes apply immediately.
struct FilterView: View {

  @Environment(\.dismiss) private var dismiss
  @Binding var filter: MediaFilter
  let genres: [TypeClass]
  let resultCount: Int

  private var years: [Int] { Array((MediaFilter.minYear...MediaFilter.maxYear).reversed()) }

  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(alignment: .leading, spacing: 24) {
          genresSection
          yearSection
          ratingSection
          Button("Filter_Reset", role: .destructive) { filter = MediaFilter() }
            .buttonStyle(.bordered)
            .frame(maxWidth: .infinity)
            .disabled(!filter.isActive)
        }
        .padding(20)
      }
      .background(Color(.systemGroupedBackground))
      .navigationTitle("Filter")
      #if os(iOS)
      .navigationBarTitleDisplayMode(.inline)
      #endif
      .toolbar {
        ToolbarItem(placement: .confirmationAction) {
          Button("Filter_Done") { dismiss() }
        }
      }
      .safeAreaInset(edge: .bottom) {
        if filter.isActive {
          Text("Filter_Results \(resultCount)")
            .font(.footnote)
            .foregroundStyle(.secondary)
            .padding(.vertical, 8)
        }
      }
    }
  }

  // MARK: - Sections

  private func section<Content: View>(_ title: LocalizedStringKey, @ViewBuilder content: () -> Content) -> some View {
    VStack(alignment: .leading, spacing: 10) {
      Text(title).font(.headline)
      content()
    }
  }

  var genresSection: some View {
    section("Filter_Genres") {
      if genres.isEmpty {
        Text("Filter_NoGenres").foregroundStyle(.secondary)
      } else {
        ChipFlow(spacing: 8) {
          ForEach(genres, id: \.id) { genre in
            chip(Text(genre.title ?? ""), selected: filter.genreIds.contains(genre.id)) {
              if filter.genreIds.contains(genre.id) { filter.genreIds.remove(genre.id) } else { filter.genreIds.insert(genre.id) }
            }
          }
        }
      }
    }
  }

  private static let decades: [(from: Int, to: Int)] = {
    let current = MediaFilter.maxYear
    return [(2020, current), (2010, 2019), (2000, 2009), (1990, 1999), (MediaFilter.minYear, 1989)]
  }()

  var yearSection: some View {
    section("Filter_Year") {
      ChipFlow(spacing: 8) {
        chip(Text("Filter_Any"), selected: filter.yearFrom == nil && filter.yearTo == nil) {
          filter.yearFrom = nil; filter.yearTo = nil
        }
        ForEach(Self.decades, id: \.from) { decade in
          let label = decade.from == MediaFilter.minYear ? "≤ \(decade.to)" : (decade.from == 2020 ? "\(decade.from)+" : "\(decade.from)–\(decade.to)")
          chip(Text(verbatim: label), selected: filter.yearFrom == decade.from && filter.yearTo == (decade.from == 2020 ? nil : decade.to)) {
            filter.yearFrom = decade.from
            filter.yearTo = decade.from == 2020 ? nil : decade.to
          }
        }
      }
      HStack {
        Picker("Filter_From", selection: $filter.yearFrom) {
          Text("Filter_Any").tag(Int?.none)
          ForEach(years, id: \.self) { Text(String($0)).tag(Int?.some($0)) }
        }
        Picker("Filter_To", selection: $filter.yearTo) {
          Text("Filter_Any").tag(Int?.none)
          ForEach(years, id: \.self) { Text(String($0)).tag(Int?.some($0)) }
        }
      }
      .pickerStyle(.menu)
    }
  }

  var ratingSection: some View {
    section("Filter_Rating") {
      minimumScoreRow(title: "Filter_Kinopoisk", from: $filter.kinopoiskFrom, to: filter.kinopoiskTo)
      minimumScoreRow(title: "Filter_IMDb", from: $filter.imdbFrom, to: filter.imdbTo)
    }
  }

  /// "Any / 6+ / 7+ / 8+ / 9+": one tap instead of a two-handle range slider.
  private func minimumScoreRow(title: LocalizedStringKey, from: Binding<Double>, to: Double) -> some View {
    VStack(alignment: .leading, spacing: 8) {
      Text(title).font(.subheadline).foregroundStyle(.secondary)
      ChipFlow(spacing: 8) {
        chip(Text("Filter_Any"), selected: from.wrappedValue == 0) { from.wrappedValue = 0 }
        ForEach([6.0, 7.0, 8.0, 9.0], id: \.self) { value in
          chip(Text(verbatim: "\(Int(value))+"), selected: from.wrappedValue == value) { from.wrappedValue = value }
        }
      }
    }
  }

  private func chip(_ label: Text, selected: Bool, action: @escaping () -> Void) -> some View {
    Button(action: action) {
      label
        .font(.subheadline.weight(selected ? .semibold : .regular))
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(selected ? Color.KinoPub.accent.opacity(0.25) : Color(.secondarySystemGroupedBackground), in: Capsule())
        .overlay(Capsule().strokeBorder(selected ? Color.KinoPub.accent : .clear, lineWidth: 1.5))
        .foregroundStyle(Color.KinoPub.text)
    }
    .buttonStyle(.plain)
    .accessibilityAddTraits(selected ? .isSelected : [])
  }
}

/// Wraps its children onto as many rows as needed.
private struct ChipFlow: Layout {
  var spacing: CGFloat = 8

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    let width = proposal.width ?? .infinity
    var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0, maxX: CGFloat = 0
    for view in subviews {
      let size = view.sizeThatFits(.unspecified)
      if x + size.width > width, x > 0 { x = 0; y += rowHeight + spacing; rowHeight = 0 }
      x += size.width + spacing
      rowHeight = max(rowHeight, size.height)
      maxX = max(maxX, x - spacing)
    }
    return CGSize(width: maxX, height: y + rowHeight)
  }

  func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
    var x = bounds.minX, y = bounds.minY, rowHeight: CGFloat = 0
    for view in subviews {
      let size = view.sizeThatFits(.unspecified)
      if x + size.width > bounds.maxX, x > bounds.minX { x = bounds.minX; y += rowHeight + spacing; rowHeight = 0 }
      view.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
      x += size.width + spacing
      rowHeight = max(rowHeight, size.height)
    }
  }
}
