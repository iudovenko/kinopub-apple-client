//
//  CatalogFilterSheet.swift
//  KinoPubUI
//
//  Discover's «Фильтры»: every criterion but the type (that is the segment row) in one sheet. Menu pickers apply
//  at once; genres, countries and custom years open their own sheets on top, which apply when they close.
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
  @Binding private var filter: CatalogFilter
  private let genres: [GenreGroup]
  private let countries: [Country]
  private let hasQuery: Bool
  @State private var sheet: Sheet?
  @Environment(\.chromeMetrics) private var metrics

  public init(filter: Binding<CatalogFilter>, genres: [GenreGroup], countries: [Country], hasQuery: Bool) {
    _filter = filter
    self.genres = genres
    self.countries = countries
    self.hasQuery = hasQuery
  }

  public var body: some View {
    NavigationStack {
      Group {
        if let titleSize = metrics.wallTitleSize {
          tvPage(titleSize: titleSize)
        } else {
          form
        }
      }
      .navigationTitle(Text("Discover_Filters"))
      .inlineNavigationTitle()
      .toolbar {
        // A TV shows no bar: Back closes its page (`tvPage`).
        if metrics.wallTitleSize == nil {
          ToolbarItem(placement: .confirmationAction) {
            Button("Filter_Done") { dismiss() }
              .accessibilityIdentifier("filter.done")
          }
        }
      }
      .sheet(item: $sheet) { sheet in
        switch sheet {
        case .genres:
          MultiSelectSheet(title: "Filter_Genres", searchPrompt: "Filter_FindGenre", filter: $filter,
                           options: genres.map { group in
                             .init(id: group.id, title: group.title,
                                   isSelected: { $0.contains(group) }, toggle: { $0.toggle(group) })
                           },
                           field: \.genreIds)
        case .countries:
          MultiSelectSheet(title: "Filter_Countries", searchPrompt: "Filter_FindCountry", filter: $filter,
                           options: countries.map { country in
                             .init(id: String(country.id), title: country.title,
                                   isSelected: { $0.countryIds.contains(country.id) },
                                   toggle: { $0.toggleCountry(country.id) })
                           },
                           field: \.countryIds)
        case .years:
          YearRangeSheet(filter: $filter)
        }
      }
    }
    .presentationDetents([.medium, .large])
  }

  private var form: some View {
    Form {
      Section {
        row("Filter_Genre", value: filter.genreValue(genres), isActive: !filter.genreIds.isEmpty,
            identifier: "filter.genre") { sheet = .genres }
        yearPicker
        Button { sheet = .years } label: {
          Label("Filter_CustomYears", systemImage: "calendar").foregroundStyle(Color.KinoPub.text)
        }
        row("Filter_Country", value: filter.countryValue(countries), isActive: !filter.countryIds.isEmpty,
            identifier: "filter.country") { sheet = .countries }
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
        .pickerStyle(.menu)
        .titledMenuRow("Filter_Quality")
        .accessibilityIdentifier("filter.quality")
      }
      if hasQuery {
        Section {
          Picker("Sort_Title", selection: $filter.sort) {
            ForEach(CatalogSort.allCases) { sort in
              Text(sort.title(hasQuery: true)).tag(sort)
            }
          }
          .pickerStyle(.menu)
          .titledMenuRow("Sort_Title")
        }
      }
      Section {
        Button("Filter_Reset", role: .destructive) { resetCriteria() }
          .disabled(filter.criteriaCount == 0)
          .accessibilityIdentifier("filter.reset")
      }
    }
  }

  /// A TV: the whole screen (a TV's sheet is a narrow card where «Готово» ran into the title): «Фильтры» in big letters
  /// on the left with how it works under it, the rows in a column beside them.
  private func tvPage(titleSize: CGFloat) -> some View {
    HStack(alignment: .top, spacing: 80) {
      VStack(alignment: .leading, spacing: 24) {
        Text("Discover_Filters")
          .font(.system(size: titleSize, weight: .heavy))
          .foregroundStyle(Color.KinoPub.text)
          .accessibilityAddTraits(.isHeader)
        Text("Filter_AppliesAtOnce")
          .font(.system(size: metrics.chipTextSize ?? 17))
          .foregroundStyle(Color.KinoPub.subtitle)
      }
      // As a TV's Settings: the page's name on the left, its rows on the right.
      .frame(width: metrics.settingsAccountWidth, alignment: .leading)
      // Only the rows take the focus: Back closes the page (a «Готово» beside them took the focus first, and the
      // rows could not be reached by Down).
      tvRows
    }
    .padding(.horizontal, metrics.screenInset)
    .padding(.top, metrics.screenVerticalInset)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    // The page's own margins, as every other page (the cover's safe area added another 80: «Фильтры» stood at 160).
    .ignoresSafeArea(.container, edges: .horizontal)
    .background(Color.KinoPub.background.ignoresSafeArea())
  }

  /// A TV: the rows as its Settings draw them, one platter each, white with dark text in focus, the value at the end
  /// and the choices in a menu. The system form drew its menu pickers as value pills whose white focus hid their white
  /// text, and its rows in three heights.
  private var tvRows: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 12) {
        row("Filter_Genre", value: filter.genreValue(genres), isActive: !filter.genreIds.isEmpty,
            identifier: "filter.genre", platter: true) { sheet = .genres }
        menuRow("Filter_Year", value: filter.yearActive ? filter.yearValue : nil) { yearChoices }
          .accessibilityIdentifier("filter.year")
        Button { sheet = .years } label: {
          Label("Filter_CustomYears", systemImage: "calendar").foregroundStyle(Color.KinoPub.text)
        }
        .settingsRowButtonStyle()
        row("Filter_Country", value: filter.countryValue(countries), isActive: !filter.countryIds.isEmpty,
            identifier: "filter.country", platter: true) { sheet = .countries }
        menuRow("Filter_Kinopoisk", value: filter.kinopoiskFrom > 0
                ? Text("Filter_KPMin \(CatalogFilter.formatScore(filter.kinopoiskFrom))") : nil) {
          ratingChoices("Filter_Kinopoisk", lower: \.kinopoiskFrom, upper: \.kinopoiskTo) { Text("Filter_KPMin \($0)") }
        }
        .accessibilityIdentifier("filter.kinopoisk")
        .padding(.top, 24)
        menuRow("Filter_IMDb", value: filter.imdbFrom > 0
                ? Text("Filter_IMDbMin \(CatalogFilter.formatScore(filter.imdbFrom))") : nil) {
          ratingChoices("Filter_IMDb", lower: \.imdbFrom, upper: \.imdbTo) { Text("Filter_IMDbMin \($0)") }
        }
        .accessibilityIdentifier("filter.imdb")
        menuRow("Filter_Quality", value: filter.quality.map { Text($0.title) }) { qualityChoices }
          .accessibilityIdentifier("filter.quality")
        if hasQuery {
          menuRow("Sort_Title", value: Text(filter.sort.title(hasQuery: true)), isActive: false) { sortChoices }
            .padding(.top, 24)
        }
        Button(role: .destructive) { resetCriteria() } label: {
          // Grey while there is nothing to reset: the row's platter does not dim a disabled label by itself.
          Text("Filter_Reset").foregroundStyle(filter.criteriaCount == 0 ? Color.KinoPub.subtitle : Color.KinoPub.text)
        }
          .settingsRowButtonStyle()
          .disabled(filter.criteriaCount == 0)
          .accessibilityIdentifier("filter.reset")
          .padding(.top, 24)
      }
      // Room for the focused row, which grows past its edges.
      .padding(24)
    }
    .scrollIndicators(.never)
  }

  /// A row whose value opens a menu of choices (a TV): «Год выхода     Любой ⌃⌄».
  private func menuRow<Choices: View>(_ title: LocalizedStringKey, value: Text?, isActive: Bool? = nil,
                                      @ViewBuilder choices: () -> Choices) -> some View {
    Menu {
      choices()
    } label: {
      HStack(spacing: 16) {
        Text(title).foregroundStyle(Color.KinoPub.text)
        Spacer(minLength: 8)
        HStack(spacing: 10) {
          (value ?? Text("Filter_Any")).lineLimit(1)
          Image(systemName: "chevron.up.chevron.down").imageScale(.small).accessibilityHidden(true)
        }
        .foregroundStyle(isActive ?? (value != nil) ? Color.KinoPub.text : Color.KinoPub.subtitle)
      }
    }
    .settingsRowButtonStyle()
  }

  private var yearChoices: some View {
    Picker(selection: Binding(get: { filter.yearPreset }, set: { filter.setYear($0) })) {
      Text("Filter_Any").tag(YearPreset?.none)
      ForEach(YearPreset.all, id: \.self) { preset in
        preset.title.tag(YearPreset?.some(preset))
      }
    } label: {
      Text("Filter_Year")
    }
    .pickerStyle(.inline)
  }

  private func ratingChoices(_ title: LocalizedStringKey, lower: WritableKeyPath<CatalogFilter, Double>,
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
    .pickerStyle(.inline)
  }

  private var qualityChoices: some View {
    Picker("Filter_Quality", selection: $filter.quality) {
      Text("Filter_Any").tag(QualityFilter?.none)
      ForEach(QualityFilter.allCases) { quality in
        Text(quality.title).tag(QualityFilter?.some(quality))
      }
    }
    .pickerStyle(.inline)
  }

  private var sortChoices: some View {
    Picker("Sort_Title", selection: $filter.sort) {
      ForEach(CatalogSort.allCases) { sort in
        Text(sort.title(hasQuery: true)).tag(sort)
      }
    }
    .pickerStyle(.inline)
  }

  /// Everything this sheet sets goes back to «any»; the type (the segment) and the order stay.
  private func resetCriteria() {
    var next = CatalogFilter(type: filter.type, sort: filter.sort)
    if next == filter { next.sort = .relevance }
    filter = next
  }

  /// `platter`: a TV's settings row (`tvRows`); else the form's plain row.
  private func row(_ title: LocalizedStringKey, value: Text?, isActive: Bool, identifier: String, platter: Bool = false,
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
    .rowButtonStyle(platter: platter)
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
    .pickerStyle(.menu)
    .titledMenuRow("Filter_Year")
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
    .pickerStyle(.menu)
    .titledMenuRow(title)
  }
}

private extension View {
  @ViewBuilder
  func rowButtonStyle(platter: Bool) -> some View {
    if platter { settingsRowButtonStyle() } else { buttonStyle(.plain) }
  }
}
