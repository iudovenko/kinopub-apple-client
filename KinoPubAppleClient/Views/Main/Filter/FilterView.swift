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

/// Filter sheet: year range, genres and minimum Kinopoisk / IMDb scores. Changes apply immediately.
struct FilterView: View {

  @Environment(\.dismiss) private var dismiss
  @Binding var filter: MediaFilter
  let genres: [TypeClass]
  let resultCount: Int

  private var years: [Int] { Array((MediaFilter.minYear...MediaFilter.maxYear).reversed()) }

  var body: some View {
    NavigationStack {
      Form {
        yearSection
        genresSection
        ratingSection
        Section {
          Button("Filter_Reset", role: .destructive) { filter = MediaFilter() }
            .disabled(!filter.isActive)
        }
      }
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

  var yearSection: some View {
    Section("Filter_Year") {
      Picker("Filter_From", selection: $filter.yearFrom) {
        Text("Filter_Any").tag(Int?.none)
        ForEach(years, id: \.self) { Text(String($0)).tag(Int?.some($0)) }
      }
      Picker("Filter_To", selection: $filter.yearTo) {
        Text("Filter_Any").tag(Int?.none)
        ForEach(years, id: \.self) { Text(String($0)).tag(Int?.some($0)) }
      }
    }
  }

  var genresSection: some View {
    Section("Filter_Genres") {
      if genres.isEmpty {
        Text("Filter_NoGenres")
          .foregroundStyle(.secondary)
      } else {
        ForEach(genres, id: \.id) { genre in
          Button {
            if filter.genreIds.contains(genre.id) {
              filter.genreIds.remove(genre.id)
            } else {
              filter.genreIds.insert(genre.id)
            }
          } label: {
            HStack {
              Text(genre.title ?? "")
                .foregroundStyle(Color.KinoPub.text)
              Spacer()
              if filter.genreIds.contains(genre.id) {
                Image(systemName: "checkmark")
                  .foregroundStyle(Color.KinoPub.accent)
              }
            }
            .contentShape(Rectangle())
          }
          .buttonStyle(.plain)
        }
      }
    }
  }

  var ratingSection: some View {
    Section("Filter_Rating") {
      rangeRow(title: "Filter_Kinopoisk", from: $filter.kinopoiskFrom, to: $filter.kinopoiskTo)
      rangeRow(title: "Filter_IMDb", from: $filter.imdbFrom, to: $filter.imdbTo)
    }
  }

  /// Two sliders (from / to) that cannot cross each other, like the range slider on the website.
  func rangeRow(title: LocalizedStringKey, from: Binding<Double>, to: Binding<Double>) -> some View {
    VStack(alignment: .leading, spacing: 6) {
      HStack {
        Text(title)
        Spacer()
        Text("\(format(from.wrappedValue)) – \(format(to.wrappedValue))")
          .foregroundStyle(.secondary)
          .monospacedDigit()
      }
      Slider(value: Binding(get: { from.wrappedValue },
                            set: { from.wrappedValue = min($0, to.wrappedValue) }),
             in: 0...10, step: 0.5)
        .tint(Color.KinoPub.accent)
      Slider(value: Binding(get: { to.wrappedValue },
                            set: { to.wrappedValue = max($0, from.wrappedValue) }),
             in: 0...10, step: 0.5)
        .tint(Color.KinoPub.accent)
    }
    .padding(.vertical, 2)
  }

  func format(_ value: Double) -> String {
    value.formatted(.number.precision(.fractionLength(0...1)))
  }
}
