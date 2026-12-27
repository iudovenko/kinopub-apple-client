//
//  HeroArt.swift
//  KinoPubUI
//
//  Full-bleed art of a banner or a page's header. The frames are wide, a phone's banner is tall: only a strip of the
//  frame fits, so it is taken around the faces (else around what the eye goes to), not blindly from the middle.
//

import SwiftUI
import Vision

/// Fills the space it is given; the caller fades and clips. Shows nothing until the picture and its crop are ready,
/// then fades in, so the art never jumps sideways.
public struct HeroArt: View {
  private let url: URL?
  private let isPoster: Bool

  @State private var loaded: Loaded?

  private struct Loaded {
    let url: URL
    let image: CGImage
    let focus: ArtFocus
  }

  /// `isPoster`: a portrait cover standing in for a missing wide frame. In a tall space it is shown as it is; in a
  /// wide one it would be a blown-up strip, so it turns into its colours.
  public init(url: URL?, isPoster: Bool = false) {
    self.url = url
    self.isPoster = isPoster
  }

  public var body: some View {
    GeometryReader { proxy in
      let size = proxy.size
      if let shown = current, size.width > 0, size.height > 0 {
        picture(shown, in: size)
          .transition(.opacity)
      }
    }
    .clipped()
    .allowsHitTesting(false)
    .accessibilityHidden(true)
    .task(id: url) { await load() }
  }

  /// What is in memory already is on the first frame.
  private var current: Loaded? {
    if let loaded, loaded.url == url { return loaded }
    guard let url, let image = ImagePipeline.shared.memoryImage(for: url), let focus = ArtFocus.cached(for: url) else { return nil }
    return Loaded(url: url, image: image, focus: focus)
  }

  private func picture(_ shown: Loaded, in size: CGSize) -> some View {
    let source = CGSize(width: shown.image.width, height: shown.image.height)
    let scale = max(size.width / source.width, size.height / source.height)
    let drawn = CGSize(width: source.width * scale, height: source.height * scale)
    let left = shown.focus.leading(window: size.width / drawn.width) * drawn.width
    let isColour = isPoster && size.width > size.height * 0.95
    return Image(decorative: shown.image, scale: 1)
      .resizable()
      .interpolation(.high)
      .frame(width: drawn.width, height: drawn.height)
      // What does not fit in height is cut at the bottom, under the fade: faces are at the top.
      .offset(x: -left)
      .frame(width: size.width, height: size.height, alignment: .topLeading)
      .blur(radius: isColour ? 40 : 0, opaque: true)
  }

  private func load() async {
    guard let url, current == nil else { return }
    guard let image = try? await ImagePipeline.shared.image(for: url) else { return }
    let focus = await ArtFocus.find(in: image, url: url)
    guard !Task.isCancelled else { return }
    withAnimation(.easeOut(duration: 0.35)) { loaded = Loaded(url: url, image: image, focus: focus) }
  }
}

/// Where the subject of a wide frame is, for cutting a narrower strip out of it.
struct ArtFocus: Equatable, Sendable {
  /// Along the width, 0...1: faces, or the most noticeable part when there are none.
  let spans: [ClosedRange<Double>]

  /// The strip's left edge (0...1 of the width) for a strip `window` wide: it holds as much of the subject as it can,
  /// centred on it, and never leaves the picture. Without a subject the middle.
  func leading(window: Double) -> Double {
    guard window < 1 else { return 0 }
    func centred(_ range: ClosedRange<Double>) -> Double {
      min(max((range.lowerBound + range.upperBound) / 2 - window / 2, 0), 1 - window)
    }
    var best: (weight: Double, group: ClosedRange<Double>)?
    for first in spans {
      // Everything that still fits beside this one, taken from its left edge on.
      let fitting = spans.filter { $0.lowerBound >= first.lowerBound && $0.upperBound <= first.lowerBound + window }
      let group = fitting.reduce(first) { min($0.lowerBound, $1.lowerBound)...max($0.upperBound, $1.upperBound) }
      // A big face counts for more than several small ones in the back.
      let weight = (fitting.isEmpty ? [first] : fitting).reduce(0) { $0 + pow($1.upperBound - $1.lowerBound, 2) }
      if weight > best?.weight ?? 0 { best = (weight, group) }
    }
    return centred(best?.group ?? 0.5...0.5)
  }

  private final class Box {
    let focus: ArtFocus
    init(_ focus: ArtFocus) { self.focus = focus }
  }

  private static let cache: NSCache<NSURL, Box> = {
    let cache = NSCache<NSURL, Box>()
    cache.countLimit = 300
    return cache
  }()

  static func cached(for url: URL) -> ArtFocus? { cache.object(forKey: url as NSURL)?.focus }

  static func find(in image: CGImage, url: URL) async -> ArtFocus {
    if let ready = cached(for: url) { return ready }
    let focus = await Task.detached(priority: .userInitiated) { find(in: image) }.value
    cache.setObject(Box(focus), forKey: url as NSURL)
    return focus
  }

  /// A portrait cover is composed for a tall frame already.
  private static func find(in image: CGImage) -> ArtFocus {
    guard image.width > image.height, let small = reduced(image) else { return ArtFocus(spans: []) }
    let handler = VNImageRequestHandler(cgImage: small)
    let faces = VNDetectFaceRectanglesRequest()
    try? handler.perform([faces])
    let found = (faces.results ?? []).map(\.boundingBox).filter { $0.width > 0.02 }
    if !found.isEmpty { return ArtFocus(spans: found.map(span)) }
    let saliency = VNGenerateAttentionBasedSaliencyImageRequest()
    try? handler.perform([saliency])
    let objects = saliency.results?.first?.salientObjects ?? []
    return ArtFocus(spans: objects.map { span($0.boundingBox) })
  }

  private static func span(_ box: CGRect) -> ClosedRange<Double> {
    let low = min(max(Double(box.minX), 0), 1)
    return low...max(low, min(Double(box.maxX), 1))
  }

  /// Enough for a face, and fast.
  private static func reduced(_ image: CGImage) -> CGImage? {
    let width = 720
    guard image.width > width else { return image }
    let height = max(image.height * width / image.width, 1)
    guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
    context.interpolationQuality = .medium
    context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
    return context.makeImage()
  }
}
