//
//  CollectionCover.swift
//  KinoPubAppleClient
//
//  A TV collection card's 16:9 cover. The API gives a collection one picture (often one film's frame, which reads as
//  that film, not as a collection), so the cover can also be drawn from the collection's first titles. TEMPORARY:
//  the variants sit behind the launch argument `-collectionCoverStyle fan|mosaic|strip` until the owner picks one;
//  without it the cover is today's single picture.
//

import SwiftUI
import KinoPubUI
import KinoPubBackend

enum CollectionCoverStyle: String {
  /// The collection's own picture (today's).
  case single
  /// Three posters fanned out over the picture, dimmed and blurred.
  case fan
  /// The frames of its first four titles, two by two.
  case mosaic
  /// The picture with a strip of its first four posters along the bottom.
  case strip

  static var current: CollectionCoverStyle {
    UserDefaults.standard.string(forKey: "collectionCoverStyle").flatMap(Self.init(rawValue:)) ?? .single
  }

  var needsItems: Bool { self != .single }
}

/// The first titles of collections, loaded only for the cards on screen (a lazy row or grid builds only those), one
/// `/v1/collections/view` request per collection, kept for the session.
@MainActor
@Observable
final class CollectionPosters {
  static let shared = CollectionPosters()
  private(set) var items: [Int: [MediaItem]] = [:]
  @ObservationIgnored private var loading: Set<Int> = []

  func load(_ id: Int, content: VideoContentService) async {
    guard items[id] == nil, !loading.contains(id) else { return }
    loading.insert(id)
    defer { loading.remove(id) }
    #if DEBUG
    if let fixture = DesignFixtures.collectionItems(id: id) { items[id] = fixture; return }
    #endif
    if let view = try? await content.fetchCollection(id: id, page: nil) {
      items[id] = Array(view.items.prefix(4))
    }
  }
}

struct CollectionCover: View {
  let collection: MediaCollection
  let size: CGSize
  let style: CollectionCoverStyle
  @Environment(\.appContext) private var appContext
  private var posters = CollectionPosters.shared

  init(collection: MediaCollection, size: CGSize, style: CollectionCoverStyle = .current) {
    self.collection = collection
    self.size = size
    self.style = style
  }

  private var titles: [MediaItem] { posters.items[collection.id] ?? [] }

  var body: some View {
    Group {
      switch style {
      case .single: picture
      case .fan: fan
      case .mosaic: mosaic
      case .strip: strip
      }
    }
    .frame(width: size.width, height: size.height)
    .clipped()
    .task(id: collection.id) {
      guard style.needsItems, collection.id > 0 else { return }
      await posters.load(collection.id, content: appContext.contentService)
    }
  }

  private var picture: some View {
    Color.KinoPub.skeleton
      .overlay { image(collection.posterURL) }
  }

  /// The picture dimmed and blurred, three posters fanned over it: the middle one in front, the others tilted behind.
  private var fan: some View {
    let height = size.height * 0.82
    let width = height * 2 / 3
    let shown = Array(titles.prefix(3))
    return ZStack {
      picture.blur(radius: 18).overlay(Color.black.opacity(0.45))
      ForEach(Array(shown.enumerated()).reversed(), id: \.element.id) { index, item in
        let offset: CGFloat = index == 0 ? 0 : (index == 1 ? -1 : 1)
        poster(item)
          .frame(width: width, height: height)
          .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
          .shadow(color: .black.opacity(0.5), radius: 10, y: 6)
          .rotationEffect(.degrees(offset * 8), anchor: .bottom)
          .offset(x: offset * width * 0.72, y: index == 0 ? 0 : height * 0.04)
          .scaleEffect(index == 0 ? 1 : 0.9)
      }
    }
  }

  /// Four frames, two by two, with a hairline between them; the picture while they load.
  private var mosaic: some View {
    let shown = Array(titles.prefix(4))
    return Group {
      if shown.count < 4 {
        picture
      } else {
        let gap: CGFloat = 3
        let cell = CGSize(width: (size.width - gap) / 2, height: (size.height - gap) / 2)
        VStack(spacing: gap) {
          ForEach(0..<2, id: \.self) { row in
            HStack(spacing: gap) {
              ForEach(0..<2, id: \.self) { column in
                Color.KinoPub.skeleton
                  .overlay { image(shown[row * 2 + column].posters.wide ?? shown[row * 2 + column].posters.medium) }
                  .frame(width: cell.width, height: cell.height)
                  .clipped()
              }
            }
          }
        }
        .background(Color.black)
      }
    }
  }

  /// The picture with its first posters in a strip along the bottom, over a shade.
  private var strip: some View {
    let height = size.height * 0.46
    let width = height * 2 / 3
    return picture
      .overlay(alignment: .bottom) {
        LinearGradient(colors: [.clear, .black.opacity(0.75)], startPoint: .top, endPoint: .bottom)
          .frame(height: size.height * 0.6)
      }
      .overlay(alignment: .bottomLeading) {
        HStack(spacing: 10) {
          ForEach(titles.prefix(4)) { item in
            poster(item)
              .frame(width: width, height: height)
              .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
              .overlay { RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(.white.opacity(0.2)) }
              .shadow(color: .black.opacity(0.5), radius: 6, y: 3)
          }
        }
        .padding(16)
      }
  }

  private func poster(_ item: MediaItem) -> some View {
    Color.KinoPub.skeleton.overlay { image(item.posters.medium) }
  }

  private func image(_ url: String?) -> some View {
    CachedImage(url: URL(string: url ?? "")) { phase in
      switch phase {
      case .success(let image): image.resizable().scaledToFill()
      case .failure: Image(systemName: "rectangle.stack").font(.largeTitle).foregroundStyle(.secondary)
      default: Color.clear
      }
    }
  }
}
