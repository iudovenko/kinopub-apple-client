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

// MARK: - Multi-select sheet

/// Searchable list with checkmarks, for genres and countries. The picks are collected in a draft and applied
/// to the bound filter on "Done" or when the sheet is swiped away: applying every toggle right away reloads the
/// screen under the sheet (shelves → catalog), which re-creates the bar and closes the sheet after the first pick.
@available(iOS 17.0, macOS 14.0, *)
struct MultiSelectSheet: View {
  @Environment(\.chromeMetrics) private var metrics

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
  /// Inside the filter's own stack (a TV): no stack and no buttons of its own, Back applies.
  let isPushed: Bool
  @State private var text = ""
  @State private var draft: CatalogFilter

  init(title: LocalizedStringKey, searchPrompt: LocalizedStringKey, filter: Binding<CatalogFilter>,
       options: [Option], field: WritableKeyPath<CatalogFilter, Set<Int>>, isPushed: Bool = false) {
    self.title = title
    self.searchPrompt = searchPrompt
    _filter = filter
    self.options = options
    self.field = field
    self.isPushed = isPushed
    _draft = State(initialValue: filter.wrappedValue)
  }

  private var visible: [Option] {
    let query = text.trimmingCharacters(in: .whitespaces)
    let matching = query.isEmpty ? options : options.filter { TextMatch.contains($0.title, query) }
    // Selected first, so the current choice is visible without scrolling.
    // Pushed, a row picked with the remote stays where it is: the ones picked before come first.
    let picked = isPushed ? filter : draft
    return matching.filter { $0.isSelected(picked) } + matching.filter { !$0.isSelected(picked) }
  }

  var body: some View {
    Group {
      if isPushed { list } else { NavigationStack { list }.presentationDetents([.medium, .large]) }
    }
    .onDisappear(perform: commit)
  }

  private var list: some View {
    Group {
      if options.isEmpty {
        VStack(spacing: 12) {
          ProgressView()
          Text("Filter_Loading")
            .foregroundStyle(Color.KinoPub.subtitle)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
      } else {
        List(visible) { option in
          let selected = option.isSelected(draft)
          Button {
            option.toggle(&draft)
          } label: {
            HStack {
              Text(option.title)
                .actionLabelColor(Color.KinoPub.text)
              Spacer()
              if selected {
                Image(systemName: "checkmark")
                  .fontWeight(.semibold)
                  .actionLabelColor(metrics.markTint)
              }
            }
            .contentShape(Rectangle())
          }
          .listRowButtonStyle()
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
      if !isPushed {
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
  /// Inside the filter's own stack (a TV), see `MultiSelectSheet`.
  private let isPushed: Bool

  init(filter: Binding<CatalogFilter>, isPushed: Bool = false) {
    self.isPushed = isPushed
    _filter = filter
    _draft = State(initialValue: filter.wrappedValue)
  }

  private var years: [Int] { Array((CatalogFilter.minYear...CatalogFilter.maxYear).reversed()) }

  var body: some View {
    Group {
      if isPushed { form } else { NavigationStack { form }.presentationDetents([.medium]) }
    }
    .onDisappear(perform: commit)
  }

  private var form: some View {
    Form {
      Picker("Filter_From", selection: Binding(get: { draft.yearFrom }, set: { value in
        draft.yearFrom = value
        if let value, let to = draft.yearTo, to < value { draft.yearTo = value }
      })) {
        Text("Filter_Any").tag(Int?.none)
        ForEach(years, id: \.self) { Text(verbatim: String($0)).tag(Int?.some($0)) }
      }
      .menuRowPicker()
      Picker("Filter_To", selection: Binding(get: { draft.yearTo }, set: { value in
        draft.yearTo = value
        if let value, let from = draft.yearFrom, from > value { draft.yearFrom = value }
      })) {
        Text("Filter_Any").tag(Int?.none)
        ForEach(years, id: \.self) { Text(verbatim: String($0)).tag(Int?.some($0)) }
      }
      .menuRowPicker()
      Section {
        Button("Filter_Reset", role: .destructive) { draft.setYear(nil) }
          .destructiveTint()
          .disabled(!draft.yearActive)
      }
    }
    .navigationTitle("Filter_Year")
    #if os(iOS)
    .navigationBarTitleDisplayMode(.inline)
    #endif
    .toolbar {
      if !isPushed {
        ToolbarItem(placement: .confirmationAction) {
          Button("Filter_Done") {
            commit()
            dismiss()
          }
        }
      }
    }
  }

  private func commit() {
    guard filter.yearFrom != draft.yearFrom || filter.yearTo != draft.yearTo else { return }
    var updated = filter   // one write, so the catalog reloads once
    updated.yearFrom = draft.yearFrom
    updated.yearTo = draft.yearTo
    filter = updated
  }
}
