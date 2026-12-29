//
//  CatalogFilterBar.swift
//  KinoPubUI
//

import SwiftUI
import KinoPubBackend

// MARK: - Labels

public extension MediaType {
  /// Singular kind under a poster: «фильм», «сериал»...
  var singularTitle: LocalizedStringKey {
    switch self {
    case .movie: return "MediaType_One_movie"
    case .serial: return "MediaType_One_serial"
    case .threeD: return "MediaType_One_3D"
    case .concert: return "MediaType_One_concert"
    case .documovie: return "MediaType_One_documovie"
    case .docuserial: return "MediaType_One_docuserial"
    case .tvshow: return "MediaType_One_tvshow"
    }
  }

  /// Plural name for the type filter ("Movies", "Series"...).
  var filterTitle: LocalizedStringKey {
    switch self {
    case .movie: return "MediaType_Movies"
    case .serial: return "MediaType_Serials"
    case .threeD: return "MediaType_3D"
    case .concert: return "MediaType_Concerts"
    case .documovie: return "MediaType_Documovies"
    case .docuserial: return "MediaType_Docuserials"
    case .tvshow: return "MediaType_TVShows"
    }
  }
}

public extension CatalogSort {
  /// `relevance` reads "Relevance" with a query and "Default" while browsing.
  func title(hasQuery: Bool) -> LocalizedStringKey {
    switch self {
    case .relevance: return hasQuery ? "CatalogSort_Relevance" : "CatalogSort_Default"
    case .new: return "CatalogSort_New"
    case .rating: return "CatalogSort_Rating"
    case .popular: return "CatalogSort_Popular"
    case .views: return "CatalogSort_Views"
    case .year: return "CatalogSort_Year"
    }
  }
}

public extension QualityFilter {
  var title: LocalizedStringKey {
    switch self {
    case .hd: return "Quality_HD"
    case .fullHD: return "Quality_FullHD"
    case .uhd: return "Quality_4K"
    }
  }
}

public extension YearPreset {
  var title: Text {
    switch self {
    case .thisYear: return Text("Filter_ThisYear")
    case .lastYear: return Text("Filter_LastYear")
    case .decade(let start): return Text("Filter_Decade \(start)")
    }
  }
}

public extension CatalogFilter {

  static func formatScore(_ value: Double) -> String {
    value.formatted(.number.precision(.fractionLength(0...1)))
  }

  var typeValue: Text? { type.map { Text($0.filterTitle) } }

  var yearValue: Text? {
    if let preset = yearPreset { return preset.title }
    guard let range = yearRange else { return nil }
    return Text(verbatim: range.lowerBound == range.upperBound ? "\(range.lowerBound)"
                : "\(range.lowerBound)–\(range.upperBound)")
  }

  var ratingValue: Text? {
    let kp = Self.formatScore(kinopoiskFrom)
    let imdb = Self.formatScore(imdbFrom)
    switch (kinopoiskActive, imdbActive) {
    case (true, true): return Text("Filter_KPAndIMDbMin \(kp) \(imdb)")
    case (true, false): return Text("Filter_KPMin \(kp)")
    case (false, true): return Text("Filter_IMDbMin \(imdb)")
    case (false, false): return nil
    }
  }

  func genreValue(_ groups: [GenreGroup]) -> Text? {
    guard !genreIds.isEmpty else { return nil }
    return Self.listValue(groups.filter { contains($0) }.map(\.title))
  }

  func countryValue(_ countries: [Country]) -> Text? {
    guard !countryIds.isEmpty else { return nil }
    let titles = countries.filter { countryIds.contains($0.id) }.map(\.title)
    return Self.listValue(titles.isEmpty ? [] : titles, fallbackCount: countryIds.count)
  }

  /// "Comedy", "Comedy +2"; the count alone while the names are not loaded yet.
  private static func listValue(_ titles: [String], fallbackCount: Int = 0) -> Text {
    guard let first = titles.first else { return Text("Filter_Selected \(max(fallbackCount, 1))") }
    return titles.count == 1 ? Text(verbatim: first) : Text("Filter_FirstAndMore \(first) \(titles.count - 1)")
  }
}

// MARK: - Bar

/// Horizontally scrolling filter chips: type, genres, year, countries, minimum rating, quality, sort and a
/// trailing reset chip with the number of active criteria. Each chip opens a menu or a sheet; menu changes apply
/// immediately to the bound filter, sheet changes when the sheet closes (see `MultiSelectSheet`).
@available(iOS 17.0, macOS 14.0, *)
public struct CatalogFilterBar: View {

  private enum Sheet: String, Identifiable {
    case genres, countries, years
    var id: String { rawValue }
  }

  @Binding private var filter: CatalogFilter
  private let genres: [GenreGroup]
  private let countries: [Country]
  private let hasQuery: Bool
  private let showsTypeChip: Bool
  @State private var sheet: Sheet?

  /// `showsTypeChip: false` when the screen picks the type elsewhere (Discover's type segments).
  public init(filter: Binding<CatalogFilter>, genres: [GenreGroup], countries: [Country], hasQuery: Bool,
              showsTypeChip: Bool = true) {
    _filter = filter
    self.genres = genres
    self.countries = countries
    self.hasQuery = hasQuery
    self.showsTypeChip = showsTypeChip
  }

  public var body: some View {
    ScrollView(.horizontal) {
      HStack(spacing: 8) {
        if showsTypeChip { typeChip }
        genreChip
        yearChip
        countryChip
        ratingChip
        qualityChip
        sortChip
        if !filter.isDefault {
          resetChip
        }
      }
      .padding(.horizontal, 16)
      .padding(.vertical, 8)
      .animation(.snappy, value: filter.isDefault)
    }
    .scrollIndicators(.never)
    .shelfScrollClip()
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

  // MARK: Chips

  private var typeChip: some View {
    Menu {
      Picker(selection: $filter.type) {
        Text("Filter_AllTypes").tag(MediaType?.none)
        ForEach(MediaType.allCases) { type in
          Text(type.filterTitle).tag(MediaType?.some(type))
        }
      } label: {
        Text("Filter_Type")
      }
      .pickerStyle(.inline)
    } label: {
      FilterChipLabel(title: "Filter_Type", value: filter.typeValue, systemImage: "film", isActive: filter.type != nil)
    }
    .filterChipAccessibility(title: "Filter_Type", value: filter.typeValue, isActive: filter.type != nil)
  }

  private var genreChip: some View {
    let value = filter.genreValue(genres)
    return Button { sheet = .genres } label: {
      FilterChipLabel(title: "Filter_Genre", value: value, isActive: !filter.genreIds.isEmpty)
    }
    .buttonStyle(.plain)
    .filterChipAccessibility(title: "Filter_Genre", value: value, isActive: !filter.genreIds.isEmpty)
    .accessibilityIdentifier("filter.genre")
  }

  private var yearChip: some View {
    Menu {
      Picker(selection: Binding(get: { filter.yearPreset }, set: { filter.setYear($0) })) {
        Text("Filter_Any").tag(YearPreset?.none)
        ForEach(YearPreset.all, id: \.self) { preset in
          preset.title.tag(YearPreset?.some(preset))
        }
      } label: {
        Text("Filter_Year")
      }
      .pickerStyle(.inline)
      Button {
        sheet = .years
      } label: {
        Label("Filter_CustomYears", systemImage: "calendar")
      }
    } label: {
      FilterChipLabel(title: "Filter_Year", value: filter.yearValue, isActive: filter.yearActive)
    }
    .filterChipAccessibility(title: "Filter_Year", value: filter.yearValue, isActive: filter.yearActive)
  }

  private var countryChip: some View {
    let value = filter.countryValue(countries)
    return Button { sheet = .countries } label: {
      FilterChipLabel(title: "Filter_Country", value: value, isActive: !filter.countryIds.isEmpty)
    }
    .buttonStyle(.plain)
    .filterChipAccessibility(title: "Filter_Country", value: value, isActive: !filter.countryIds.isEmpty)
  }

  private var ratingChip: some View {
    let isActive = filter.kinopoiskActive || filter.imdbActive
    return Menu {
      Picker(selection: minimum(\.kinopoiskFrom, upper: \.kinopoiskTo)) {
        Text("Filter_Any").tag(0.0)
        ForEach(CatalogFilter.ratingThresholds, id: \.self) { value in
          Text("Filter_KPMin \(CatalogFilter.formatScore(value))").tag(value)
        }
      } label: {
        Text("Filter_Kinopoisk")
      }
      .pickerStyle(.menu)
      Picker(selection: minimum(\.imdbFrom, upper: \.imdbTo)) {
        Text("Filter_Any").tag(0.0)
        ForEach(CatalogFilter.ratingThresholds, id: \.self) { value in
          Text("Filter_IMDbMin \(CatalogFilter.formatScore(value))").tag(value)
        }
      } label: {
        Text("Filter_IMDb")
      }
      .pickerStyle(.menu)
    } label: {
      FilterChipLabel(title: "Filter_Rating", value: filter.ratingValue, systemImage: "star", isActive: isActive)
    }
    .filterChipAccessibility(title: "Filter_Rating", value: filter.ratingValue, isActive: isActive)
  }

  /// A "minimum score" binding: picking a threshold also opens the upper bound (the chip offers minimums only).
  private func minimum(_ lower: WritableKeyPath<CatalogFilter, Double>,
                       upper: WritableKeyPath<CatalogFilter, Double>) -> Binding<Double> {
    Binding(get: { filter[keyPath: lower] },
            set: { value in
              filter[keyPath: lower] = value
              filter[keyPath: upper] = 10
            })
  }

  private var qualityChip: some View {
    let value = filter.quality.map { Text($0.title) }
    return Menu {
      Picker(selection: $filter.quality) {
        Text("Filter_Any").tag(QualityFilter?.none)
        ForEach(QualityFilter.allCases) { quality in
          Text(quality.title).tag(QualityFilter?.some(quality))
        }
      } label: {
        Text("Filter_Quality")
      }
      .pickerStyle(.inline)
    } label: {
      FilterChipLabel(title: "Filter_Quality", value: value, isActive: filter.quality != nil)
    }
    .filterChipAccessibility(title: "Filter_Quality", value: value, isActive: filter.quality != nil)
  }

  private var sortChip: some View {
    let isActive = filter.sort != .relevance
    let value = Text(filter.sort.title(hasQuery: hasQuery))
    return Menu {
      Picker(selection: $filter.sort) {
        ForEach(CatalogSort.allCases) { sort in
          Text(sort.title(hasQuery: hasQuery)).tag(sort)
        }
      } label: {
        Text("Sort_Title")
      }
      .pickerStyle(.inline)
    } label: {
      FilterChipLabel(title: "Sort_Title", value: value, systemImage: "arrow.up.arrow.down", isActive: isActive)
    }
    .accessibilityLabel(Text("Sort_Title"))
    .accessibilityValue(value)
  }

  private var resetChip: some View {
    Button {
      filter.reset()
    } label: {
      Label {
        if filter.activeCount > 0 {
          Text("Filter_ResetCount \(filter.activeCount)")
        } else {
          Text("Filter_ResetShort")
        }
      } icon: {
        Image(systemName: "xmark.circle.fill")
      }
      .font(.subheadline.weight(.semibold))
      .foregroundStyle(Color.KinoPub.accent)
      .padding(.horizontal, 12)
      .padding(.vertical, 8)
      .overlay { Capsule().strokeBorder(Color.KinoPub.accent, lineWidth: 1) }
      .contentShape(Capsule())
    }
    .buttonStyle(.plain)
    .motionTransition(.scale.combined(with: .opacity))
  }
}

// MARK: - Multi-select sheet

/// Searchable list with checkmarks, for genres and countries. The picks are collected in a draft and applied
/// to the bound filter on "Done" or when the sheet is swiped away: applying every toggle right away reloads the
/// screen under the sheet (shelves → catalog), which re-creates the bar and closes the sheet after the first pick.
@available(iOS 17.0, macOS 14.0, *)
struct MultiSelectSheet: View {

  struct Option: Identifiable {
    let id: String
    let title: String
    let isSelected: (CatalogFilter) -> Bool
    let toggle: (inout CatalogFilter) -> Void
  }

  @Environment(\.dismiss) private var dismiss
  let title: LocalizedStringKey
  let searchPrompt: LocalizedStringKey
  @Binding var filter: CatalogFilter
  let options: [Option]
  /// The criterion this sheet edits: only it is copied back, so nothing else changed meanwhile is overwritten.
  let field: WritableKeyPath<CatalogFilter, Set<Int>>
  @State private var text = ""
  @State private var draft: CatalogFilter
  /// The list has been empty for a while: the server did not give it (it was loading for good before).
  @State private var gaveUp = false

  init(title: LocalizedStringKey, searchPrompt: LocalizedStringKey, filter: Binding<CatalogFilter>,
       options: [Option], field: WritableKeyPath<CatalogFilter, Set<Int>>) {
    self.title = title
    self.searchPrompt = searchPrompt
    _filter = filter
    self.options = options
    self.field = field
    _draft = State(initialValue: filter.wrappedValue)
  }

  private var visible: [Option] {
    let query = text.trimmingCharacters(in: .whitespaces)
    let matching = query.isEmpty ? options : options.filter { TextMatch.contains($0.title, query) }
    // Selected first, so the current choice is visible without scrolling.
    return matching.filter { $0.isSelected(draft) } + matching.filter { !$0.isSelected(draft) }
  }

  var body: some View {
    NavigationStack {
      Group {
        if options.isEmpty {
          VStack(spacing: 12) {
            if gaveUp {
              Image(systemName: "exclamationmark.icloud").font(.title).foregroundStyle(Color.KinoPub.subtitle)
              Text("Filter_LoadFailed")
                .foregroundStyle(Color.KinoPub.subtitle)
                .multilineTextAlignment(.center)
                .accessibilityIdentifier("filter.options.failed")
            } else {
              ProgressView()
              Text("Filter_Loading")
                .foregroundStyle(Color.KinoPub.subtitle)
            }
          }
          .padding()
          .frame(maxWidth: .infinity, maxHeight: .infinity)
          // The lists come with the page (retried there); still nothing after a while means they will not come.
          .task {
            try? await Task.sleep(for: .seconds(8))
            gaveUp = true
          }
        } else {
          List(visible) { option in
            let selected = option.isSelected(draft)
            Button {
              option.toggle(&draft)
            } label: {
              HStack {
                Text(option.title)
                  .foregroundStyle(Color.KinoPub.text)
                Spacer()
                if selected {
                  Image(systemName: "checkmark")
                    .fontWeight(.semibold)
                    .foregroundStyle(Color.KinoPub.accent)
                }
              }
              .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(selected ? .isSelected : [])
          }
          .listSearchable(text: $text, prompt: Text(searchPrompt))
        }
      }
      .navigationTitle(title)
      #if os(iOS)
      .navigationBarTitleDisplayMode(.inline)
      #endif
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button("Search_Clear") { draft[keyPath: field] = [] }
            .disabled(!options.contains { $0.isSelected(draft) })
        }
        ToolbarItem(placement: .confirmationAction) {
          Button("Filter_Done") {
            commit()
            dismiss()
          }
        }
      }
    }
    .presentationDetents([.medium, .large])
    .onDisappear(perform: commit)
  }

  private func commit() {
    if filter[keyPath: field] != draft[keyPath: field] { filter[keyPath: field] = draft[keyPath: field] }
  }
}

// MARK: - Year range sheet

@available(iOS 17.0, macOS 14.0, *)
struct YearRangeSheet: View {

  @Environment(\.dismiss) private var dismiss
  @Binding var filter: CatalogFilter
  /// Applied on "Done" or dismissal, like `MultiSelectSheet`.
  @State private var draft: CatalogFilter

  init(filter: Binding<CatalogFilter>) {
    _filter = filter
    _draft = State(initialValue: filter.wrappedValue)
  }

  private var years: [Int] { Array((CatalogFilter.minYear...CatalogFilter.maxYear).reversed()) }

  var body: some View {
    NavigationStack {
      Form {
        Picker("Filter_From", selection: Binding(get: { draft.yearFrom }, set: { value in
          draft.yearFrom = value
          if let value, let to = draft.yearTo, to < value { draft.yearTo = value }
        })) {
          Text("Filter_Any").tag(Int?.none)
          ForEach(years, id: \.self) { Text(verbatim: String($0)).tag(Int?.some($0)) }
        }
        Picker("Filter_To", selection: Binding(get: { draft.yearTo }, set: { value in
          draft.yearTo = value
          if let value, let from = draft.yearFrom, from > value { draft.yearFrom = value }
        })) {
          Text("Filter_Any").tag(Int?.none)
          ForEach(years, id: \.self) { Text(verbatim: String($0)).tag(Int?.some($0)) }
        }
        Section {
          Button("Filter_Reset", role: .destructive) { draft.setYear(nil) }
            .disabled(!draft.yearActive)
        }
      }
      .navigationTitle("Filter_Year")
      #if os(iOS)
      .navigationBarTitleDisplayMode(.inline)
      #endif
      .toolbar {
        ToolbarItem(placement: .confirmationAction) {
          Button("Filter_Done") {
            commit()
            dismiss()
          }
        }
      }
    }
    .presentationDetents([.medium])
    .onDisappear(perform: commit)
  }

  private func commit() {
    guard filter.yearFrom != draft.yearFrom || filter.yearTo != draft.yearTo else { return }
    var updated = filter   // one write, so the catalog reloads once
    updated.yearFrom = draft.yearFrom
    updated.yearTo = draft.yearTo
    filter = updated
  }
}
