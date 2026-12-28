//
//  CollectionCover.swift
//  KinoPubAppleClient
//
//  A TV collection card's 16:9 cover. The API gives a collection one picture (often one film's frame, which reads as
//  that film, not as a collection), so the cover fans out three of the collection's first posters over that picture,
//  dimmed and blurred (the owner's pick, 29.12.2026). While the titles load, or when a collection has fewer than three,
//  the cover is the picture itself, at the same size.
//

import SwiftUI
import KinoPubUI
import KinoPubBackend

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
      items[id] = Array(view.items.prefix(3))
    }
  }
}

struct CollectionCover: View {
  let collection: MediaCollection
  let size: CGSize
  @Environment(\.appContext) private var appContext
  private var posters = CollectionPosters.shared

  init(collection: MediaCollection, size: CGSize) {
    self.collection = collection
    self.size = size
  }

  /// The three posters of the fan, or nil while they load or when the collection has fewer.
  private var fanned: [MediaItem]? {
    guard let titles = posters.items[collection.id], titles.count >= 3 else { return nil }
    return Array(titles.prefix(3))
  }

  var body: some View {
    let fanned = fanned
    // The picture stays underneath: the fan fades in over it, so the card neither jumps nor flashes.
    ZStack {
      picture
      if let fanned {
        fan(fanned).transition(.opacity)
      }
    }
    .frame(width: size.width, height: size.height)
    .clipped()
    .animation(.easeInOut(duration: 0.3), value: fanned != nil)
    .task(id: collection.id) {
      guard collection.id > 0 else { return }
      await posters.load(collection.id, content: appContext.contentService)
    }
  }

  private var picture: some View {
    Color.KinoPub.skeleton
      .overlay { image(collection.posterURL) }
  }

  /// The picture dimmed and blurred, three posters fanned over it: the middle one in front, the others tilted behind.
  private func fan(_ shown: [MediaItem]) -> some View {
    let height = size.height * 0.82
    let width = height * 2 / 3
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
    .frame(width: size.width, height: size.height)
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
