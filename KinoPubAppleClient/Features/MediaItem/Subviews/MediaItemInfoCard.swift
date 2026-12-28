//
//  MediaItemInfoCard.swift
//  KinoPubAppleClient
//

import SwiftUI
import KinoPubUI
import KinoPubBackend

/// Facts of a title in a glass card beside the details (iPad) or under the episodes (phone): running time, country,
/// genre, quality, subtitles, voiceovers. Facts without a value are left out.
struct MediaItemInfoCard: View {

  var model: MediaItemModel
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize
  @Environment(\.chromeMetrics) private var metrics
  private var scale: CGFloat { metrics.factsScale }

  private struct Fact: Identifiable {
    let key: LocalizedStringKey
    /// Longest first; the card shows the first that fits in two lines.
    let values: [String]
    /// Every value on a line of its own, none left out.
    var listsAll = false
    var value: String { values.first ?? "" }
    var id: String { value }
  }

  private var item: MediaItem { model.mediaItem }

  private var runtime: Fact? {
    fact("MediaItem_Duration", model.hasSeasons ? item.episodeRuntime : item.movieRuntime)
  }
  /// Whole names only: «США, Великобритания и ещё 1», or «США и ещё 2» when that does not fit in two lines.
  private var country: Fact? {
    facts("MediaItem_Country", MediaItemModel.listVariants(item.countries.compactMap(\.title), sentence: false))
  }
  /// «Боевик, фэнтези, приключения»: one sentence, as in the mockup.
  private var genre: Fact? { fact("MediaItem_Genre", MediaItemModel.sentenceList(item.genres.compactMap(\.title))) }
  private var quality: Fact? { fact("MediaItem_Quality", model.qualities.joined(separator: ", ")) }
  private var subtitles: Fact? { facts("MediaItem_Subtitles", MediaItemModel.listVariants(model.subtitleNames, sentence: true)) }
  private var voice: Fact? {
    let all = model.voiceovers
    return all.isEmpty ? nil : Fact(key: "MediaItem_Voice", values: all, listsAll: true)
  }

  private func fact(_ key: LocalizedStringKey, _ value: String?) -> Fact? {
    guard let value, !value.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
    return Fact(key: key, values: [value])
  }

  private func facts(_ key: LocalizedStringKey, _ values: [String]) -> Fact? {
    values.isEmpty ? nil : Fact(key: key, values: values)
  }

  var body: some View {
    Group {
      if dynamicTypeSize.isAccessibilitySize {
        VStack(alignment: .leading, spacing: 14 * scale) {
          ForEach([runtime, country, genre, quality, subtitles, voice].compactMap { $0 }) { cell($0) }
        }
      } else {
        Grid(alignment: .topLeading, horizontalSpacing: 14 * scale, verticalSpacing: 14 * scale) {
          pair(runtime, country)
          if let genre { GridRow { cell(genre).gridCellColumns(2) } }
          pair(quality, subtitles)
          if let voice { GridRow { cell(voice).gridCellColumns(2) } }
        }
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(16 * scale)
    .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 20 * scale, style: .continuous))
    .skeleton(enabled: !model.itemLoaded)
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("mediaItem.info")
  }

  /// Two short facts side by side; a single one takes the row.
  @ViewBuilder
  private func pair(_ first: Fact?, _ second: Fact?) -> some View {
    switch (first, second) {
    case let (first?, second?):
      GridRow {
        cell(first)
        cell(second)
      }
    case let (only?, nil), let (nil, only?):
      GridRow { cell(only).gridCellColumns(2) }
    default:
      EmptyView()
    }
  }

  private func cell(_ fact: Fact) -> some View {
    VStack(alignment: .leading, spacing: 2 * scale) {
      Text(fact.key)
        .font(.system(size: 12 * scale, weight: .semibold))
        .foregroundStyle(Color.KinoPub.subtitle)
      // Soft hyphens in long words only: «Великобри-тания» instead of «Великобритани…», but «Русский, / английский»
      // breaks at the comma.
      let values = fact.values.map { Hyphenation.soft($0, minLength: 12) }
      if fact.listsAll {
        FactList(values: values, size: 14 * scale)
      } else {
        FactValue(values: values, size: 14 * scale)
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .accessibilityElement(children: .combine)
  }
}

/// «Режиссёр и актёры»: names as chips that open the person's titles (the API has no photos).
struct MediaItemPeopleSection: View {

  var mediaItem: MediaItem
  var collapsedCount: Int
  @ScaledMetric(relativeTo: .subheadline) private var labelWidth: CGFloat = 96
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize
  @Environment(\.chromeMetrics) private var metrics

  static func hasPeople(_ item: MediaItem) -> Bool {
    !PeopleParser.names(from: item.director).isEmpty || !PeopleParser.names(from: item.cast).isEmpty
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      Text("MediaItem_People")
        .font(metrics.sectionTitleSize.map { .system(size: $0, weight: .heavy) } ?? .title2.weight(.heavy))
        .foregroundStyle(Color.KinoPub.text)
        .accessibilityAddTraits(.isHeader)
      let directors = PeopleParser.names(from: mediaItem.director)
      let cast = PeopleParser.names(from: mediaItem.cast)
      if !directors.isEmpty { line("Person_Director", names: directors, role: .director) }
      if !cast.isEmpty { line("MediaItem_Starring", names: cast, role: .actor) }
    }
  }

  private func line(_ label: LocalizedStringKey, names: [String], role: PersonQuery.Role) -> some View {
    // Over the names on an iPhone and an iPad: beside them it left room for one name in a row.
    let isStacked = metrics.showsArtHeaders || dynamicTypeSize.isAccessibilitySize
    let layout = isStacked
      ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
      : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 12))
    return layout {
      Text(label)
        .font(metrics.chipTextSize.map { .system(size: $0, weight: .semibold) } ?? .subheadline.weight(.semibold))
        .foregroundStyle(Color.KinoPub.subtitle)
        .frame(width: isStacked ? nil : (metrics.peopleLabelWidth ?? labelWidth), alignment: .leading)
      PeoplePills(names: names, role: role, collapsedCount: collapsedCount)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
  }
}

/// Names as tappable chips; a long cast shows the first few and a «more» chip.
private struct PeoplePills: View {
  let names: [String]
  let role: PersonQuery.Role
  let collapsedCount: Int
  @State private var expanded = false
  @Environment(\.chromeMetrics) private var metrics

  private var font: Font { .system(size: metrics.chipTextSize ?? 14, weight: .semibold) }

  var body: some View {
    let visible = expanded ? names : Array(names.prefix(collapsedCount))
    ChipFlow(spacing: 8) {
      ForEach(visible, id: \.self) { name in
        NavigationLink(value: AppRoute.person(PersonQuery(name: name, role: role))) {
          Text(name)
            .font(font)
            .foregroundStyle(Color.KinoPub.text)
            .padding(.horizontal, metrics.chipPadding ?? 14)
            .frame(height: metrics.chipHeight ?? 32)
            .background(Color.white.opacity(0.08), in: Capsule())
            .overlay { Capsule().strokeBorder(Color.white.opacity(0.1)) }
            .contentShape(Capsule())
        }
        .chipButtonStyle()
        .accessibilityIdentifier("title.person")
      }
      if names.count > collapsedCount {
        Button { withAnimation(.snappy) { expanded.toggle() } } label: {
          Group {
            if expanded { Text("Person_Less") } else { Text("Person_More \(names.count - collapsedCount)") }
          }
          // «Ещё N» is a chip like the names, as in the mockup.
          .font(font)
          .foregroundStyle(Color.KinoPub.subtitle)
          .padding(.horizontal, metrics.chipPadding ?? 14)
          .frame(height: metrics.chipHeight ?? 32)
          .background(Color.white.opacity(0.05), in: Capsule())
          .overlay { Capsule().strokeBorder(Color.white.opacity(0.1)) }
          .contentShape(Capsule())
        }
        .chipButtonStyle()
      }
    }
  }
}


/// All the values, each on its own line; a long list takes two columns where the card is wide enough.
private struct FactList: View {
  let values: [String]
  var size: CGFloat = 14
  @State private var width: CGFloat = 0

  var body: some View {
    let columns = values.count > 4 && width >= size * 40 ? 2 : 1
    let rows = (values.count + columns - 1) / columns
    HStack(alignment: .top, spacing: size) {
      ForEach(0..<columns, id: \.self) { column in
        VStack(alignment: .leading, spacing: size * 0.2) {
          ForEach(Array(values.dropFirst(column * rows).prefix(rows)), id: \.self) { value in
            Text(verbatim: value)
              .font(.system(size: size))
              .foregroundStyle(Color.KinoPub.text)
              .fixedSize(horizontal: false, vertical: true)
          }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
      }
    }
    .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
  }
}

/// The first of `values` that fits in two lines of the column; the last one otherwise.
private struct FactValue: View {
  let values: [String]
  /// The text size; the «fits in two lines» measure uses the same.
  var size: CGFloat = 14
  @State private var width: CGFloat = 0

  var body: some View {
    Text(verbatim: chosen)
      .font(.system(size: size))
      .foregroundStyle(Color.KinoPub.text)
      .lineLimit(3)
      .fixedSize(horizontal: false, vertical: true)
      .frame(maxWidth: .infinity, alignment: .leading)
      .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
  }

  private var chosen: String {
    guard width > 0, values.count > 1 else { return values.first ?? "" }
    let font = PlotTruncation.Font.systemFont(ofSize: size)
    let attributes: [NSAttributedString.Key: Any] = [.font: font]
    func height(_ text: String) -> CGFloat {
      NSAttributedString(string: text, attributes: attributes)
        .boundingRect(with: CGSize(width: width, height: .greatestFiniteMagnitude),
                      options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil).height
    }
    let twoLines = height("А\nА") + 1
    return values.first { height($0) <= twoLines } ?? values.last ?? ""
  }
}
