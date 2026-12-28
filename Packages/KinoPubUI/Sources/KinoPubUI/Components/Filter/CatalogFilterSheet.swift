//
//  CatalogFilterSheet.swift
//  KinoPubUI
//
//  Discover's «Фильтры»: every criterion but the type (that is the segment row) in one sheet. Menu pickers apply
//  at once; genres, countries and custom years open their own sheets on top, which apply when they close. On a TV
//  every list opens inside the sheet, as in the system Settings, and Back leads out.
//

import SwiftUI
import KinoPubBackend

@available(iOS 17.0, macOS 14.0, *)
public struct CatalogFilterSheet: View {

  private enum Sheet: String, Identifiable {
    case genres, countries, years
    var id: String { rawValue }
  }

  @Environment(\.dismiss) private var dismiss
  @Environment(\.chromeMetrics) private var metrics
  @Binding private var filter: CatalogFilter
  private let genres: [GenreGroup]
  private let countries: [Country]
  private let hasQuery: Bool
  @State private var sheet: Sheet?

  public init(filter: Binding<CatalogFilter>, genres: [GenreGroup], countries: [Country], hasQuery: Bool) {
    _filter = filter
    self.genres = genres
    self.countries = countries
    self.hasQuery = hasQuery
  }

  public var body: some View {
    NavigationStack {
      Form {
        Section {
          row("Filter_Genre", value: filter.genreValue(genres), isActive: !filter.genreIds.isEmpty,
              identifier: "filter.genre", opens: .genres)
          yearPicker
          customYears
          row("Filter_Country", value: filter.countryValue(countries), isActive: !filter.countryIds.isEmpty,
              identifier: "filter.country", opens: .countries)
        }
        Section {
          ratingPicker("Filter_Kinopoisk", lower: \.kinopoiskFrom, upper: \.kinopoiskTo) { Text("Filter_KPMin \($0)") }
            .accessibilityIdentifier("filter.kinopoisk")
          ratingPicker("Filter_IMDb", lower: \.imdbFrom, upper: \.imdbTo) { Text("Filter_IMDbMin \($0)") }
            .accessibilityIdentifier("filter.imdb")
          Picker("Filter_Quality", selection: $filter.quality) {
            Text("Filter_Any").tag(QualityFilter?.none)
            ForEach(QualityFilter.allCases) { quality in
              Text(quality.title).tag(QualityFilter?.some(quality))
            }
          }
          .menuRowPicker()
          .accessibilityIdentifier("filter.quality")
        }
        if hasQuery {
          Section {
            Picker("Sort_Title", selection: $filter.sort) {
              ForEach(CatalogSort.allCases) { sort in
                Text(sort.title(hasQuery: true)).tag(sort)
              }
            }
            .menuRowPicker()
          }
        }
        Section {
          Button("Filter_Reset", role: .destructive) { resetCriteria() }
            .destructiveTint()
            .disabled(filter.criteriaCount == 0)
            .accessibilityIdentifier("filter.reset")
        }
      }
      .navigationTitle(Text("Discover_Filters"))
      .inlineNavigationTitle()
      .toolbar {
        if !metrics.pushesFilterLists {
          ToolbarItem(placement: .confirmationAction) {
            Button("Filter_Done") { dismiss() }
              .accessibilityIdentifier("filter.done")
          }
        }
      }
      .navigationDestination(for: Sheet.self) { criterion($0) }
      .sheet(item: $sheet) { criterion($0) }
    }
    .padding(.horizontal, metrics.filterSheetSize == nil ? 0 : 60)
    .frame(width: metrics.filterSheetSize?.width, height: metrics.filterSheetSize?.height)
    .presentationDetents([.medium, .large])
  }

  @ViewBuilder
  private func criterion(_ sheet: Sheet) -> some View {
    switch sheet {
    case .genres:
      MultiSelectSheet(title: "Filter_Genres", searchPrompt: "Filter_FindGenre", filter: $filter,
                       options: genres.map { group in
                         .init(id: group.id, title: group.title,
                               isSelected: { $0.contains(group) }, toggle: { $0.toggle(group) })
                       },
                       field: \.genreIds, isPushed: metrics.pushesFilterLists)
    case .countries:
      MultiSelectSheet(title: "Filter_Countries", searchPrompt: "Filter_FindCountry", filter: $filter,
                       options: countries.map { country in
                         .init(id: String(country.id), title: country.title,
                               isSelected: { $0.countryIds.contains(country.id) },
                               toggle: { $0.toggleCountry(country.id) })
                       },
                       field: \.countryIds, isPushed: metrics.pushesFilterLists)
    case .years:
      YearRangeSheet(filter: $filter, isPushed: metrics.pushesFilterLists)
    }
  }

  /// Everything this sheet sets goes back to «any»; the type (the segment) and the order stay.
  private func resetCriteria() {
    var next = CatalogFilter(type: filter.type, sort: filter.sort)
    if next == filter { next.sort = .relevance }
    filter = next
  }

  @ViewBuilder
  private var customYears: some View {
    if metrics.pushesFilterLists {
      NavigationLink("Filter_CustomYears", value: Sheet.years)
    } else {
      Button { sheet = .years } label: {
        Label("Filter_CustomYears", systemImage: "calendar").foregroundStyle(Color.KinoPub.text)
      }
    }
  }

  @ViewBuilder
  private func row(_ title: LocalizedStringKey, value: Text?, isActive: Bool, identifier: String,
                   opens sheet: Sheet) -> some View {
    if metrics.pushesFilterLists {
      // The system draws the row, its focus and the arrow.
      NavigationLink(value: sheet) {
        LabeledContent { (value ?? Text("Filter_Any")).lineLimit(1) } label: { Text(title) }
      }
      .filterChipAccessibility(title: title, value: value, isActive: isActive)
      .accessibilityIdentifier(identifier)
    } else {
      sheetRow(title, value: value, isActive: isActive, identifier: identifier) { self.sheet = sheet }
    }
  }

  private func sheetRow(_ title: LocalizedStringKey, value: Text?, isActive: Bool, identifier: String,
                        action: @escaping () -> Void) -> some View {
    Button(action: action) {
      LabeledContent {
        HStack(spacing: 6) {
          (value ?? Text("Filter_Any"))
            .foregroundStyle(isActive ? Color.KinoPub.text : Color.KinoPub.subtitle)
            .lineLimit(1)
          Image(systemName: "chevron.right")
            .font(.footnote.weight(.semibold))
            .foregroundStyle(Color.KinoPub.subtitle)
        }
      } label: {
        Text(title).foregroundStyle(Color.KinoPub.text)
      }
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .filterChipAccessibility(title: title, value: value, isActive: isActive)
    .accessibilityIdentifier(identifier)
  }

  private var yearPicker: some View {
    Picker(selection: Binding(get: { filter.yearPreset }, set: { filter.setYear($0) })) {
      Text("Filter_Any").tag(YearPreset?.none)
      ForEach(YearPreset.all, id: \.self) { preset in
        preset.title.tag(YearPreset?.some(preset))
      }
      if filter.yearActive && filter.yearPreset == nil, let value = filter.yearValue {
        value.tag(YearPreset?.none)
      }
    } label: {
      Text("Filter_Year")
    } currentValueLabel: {
      filter.yearValue ?? Text("Filter_Any")
    }
    .menuRowPicker()
    .accessibilityIdentifier("filter.year")
  }

  private func ratingPicker(_ title: LocalizedStringKey, lower: WritableKeyPath<CatalogFilter, Double>,
                            upper: WritableKeyPath<CatalogFilter, Double>,
                            label: @escaping (String) -> Text) -> some View {
    Picker(title, selection: Binding(get: { filter[keyPath: lower] },
                                     set: { value in
                                       filter[keyPath: lower] = value
                                       filter[keyPath: upper] = 10
                                     })) {
      Text("Filter_Any").tag(0.0)
      ForEach(CatalogFilter.ratingThresholds, id: \.self) { value in
        label(CatalogFilter.formatScore(value)).tag(value)
      }
    }
    .menuRowPicker()
  }
}
