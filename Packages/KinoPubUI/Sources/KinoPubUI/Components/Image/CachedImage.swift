//
//  CachedImage.swift
//  KinoPubUI
//
//  Drop-in replacement for `AsyncImage` backed by `ImagePipeline` (memory + disk cache, works offline for images
//  seen before). The initializers mirror AsyncImage, so swapping is a one-word change.
//

import SwiftUI

public struct CachedImage<Content: View>: View {

  private let url: URL?
  private let scale: CGFloat
  private let pinned: Bool
  private let transaction: Transaction
  private let content: (AsyncImagePhase) -> Content
  private let pipeline: ImagePipeline

  @State private var loaded: LoadedPhase?

  /// Same as `AsyncImage(url:scale:transaction:content:)`. `pinned` keeps the file in permanent storage
  /// (posters of downloaded titles). The default transaction fades the image in.
  public init(url: URL?,
              scale: CGFloat = 1,
              pinned: Bool = false,
              transaction: Transaction = Transaction(animation: .easeIn(duration: 0.25)),
              pipeline: ImagePipeline = .shared,
              @ViewBuilder content: @escaping (AsyncImagePhase) -> Content) {
    self.url = url
    self.scale = scale
    self.pinned = pinned
    self.transaction = transaction
    self.pipeline = pipeline
    self.content = content
  }

  /// Same as `AsyncImage(url:scale:content:placeholder:)`; the placeholder also stays on failure.
  public init<I: View, P: View>(url: URL?,
                                scale: CGFloat = 1,
                                pinned: Bool = false,
                                pipeline: ImagePipeline = .shared,
                                @ViewBuilder content: @escaping (Image) -> I,
                                @ViewBuilder placeholder: @escaping () -> P) where Content == _ConditionalContent<I, P> {
    self.init(url: url, scale: scale, pinned: pinned, pipeline: pipeline) { phase in
      if let image = phase.image {
        content(image)
      } else {
        placeholder()
      }
    }
  }

  public var body: some View {
    content(currentPhase)
      .task(id: url) { await load() }
  }

  /// Memory hits render on the first frame, without a placeholder flash.
  private var currentPhase: AsyncImagePhase {
    if let loaded, loaded.url == url { return loaded.phase }
    if let url, let image = pipeline.memoryImage(for: url) {
      return .success(Image(decorative: image, scale: scale))
    }
    return .empty
  }

  private func load() async {
    guard let url else {
      loaded = nil
      return
    }
    if let image = pipeline.memoryImage(for: url) {
      loaded = LoadedPhase(url: url, phase: .success(Image(decorative: image, scale: scale)))
      if pinned { await pipeline.prefetch(url, pinned: true) }
      return
    }
    do {
      let image = try await pipeline.image(for: url, pinned: pinned)
      guard !Task.isCancelled else { return }
      withTransaction(transaction) {
        loaded = LoadedPhase(url: url, phase: .success(Image(decorative: image, scale: scale)))
      }
    } catch {
      guard !Task.isCancelled else { return }
      withTransaction(transaction) {
        loaded = LoadedPhase(url: url, phase: .failure(error))
      }
    }
  }
}

private struct LoadedPhase {
  let url: URL
  let phase: AsyncImagePhase
}

#Preview {
  CachedImage(url: URL(string: "https://example.com/poster.jpg")) { phase in
    switch phase {
    case .success(let image): image.resizable().scaledToFit()
    case .failure: Image(systemName: "film")
    default: ProgressView()
    }
  }
  .frame(width: 160, height: 240)
}
