//
//  ArtBackdrop.swift
//  KinoPubUI
//
//  A whole screen behind a title: its art blurred to plain colour and dimmed, so the page takes the title's mood
//  and white text stays readable anywhere on it. Another title's colours come up over the old ones once they are
//  ready, so the page never goes through black in between.
//

import CoreImage
import CoreImage.CIFilterBuiltins
import SwiftUI

public struct ArtBackdrop: View {
  private let url: URL?

  /// The colours on screen; while they change, the old ones with the new ones coming up on top.
  @State private var layers: [Layer] = []

  private struct Layer: Identifiable {
    let id = UUID()
    let url: URL
    let image: CGImage
  }

  private static let fade: Double = 0.9

  public init(url: URL?) {
    self.url = url
  }

  public var body: some View {
    Color.KinoPub.background
      .overlay {
        ZStack {
          ForEach(layers) { layer in
            Image(decorative: layer.image, scale: 1)
              .resizable()
              .interpolation(.high)
              // The old colours stay whole under the new ones and leave unseen.
              .transition(.asymmetric(insertion: .opacity, removal: .identity))
          }
        }
        .compositingGroup()
        .opacity(0.42)
      }
      .clipped()
      .ignoresSafeArea()
      .allowsHitTesting(false)
      .accessibilityHidden(true)
      .task(id: url) { await show(url) }
  }

  /// Without art, or when it fails to load, what is on screen stays.
  private func show(_ url: URL?) async {
    guard let url, layers.last?.url != url, let image = await ArtWash.image(for: url), !Task.isCancelled else { return }
    let layer = Layer(url: url, image: image)
    withAnimation(.easeInOut(duration: Self.fade)) {
      layers.append(layer)
    } completion: {
      guard let index = layers.firstIndex(where: { $0.id == layer.id }) else { return }
      layers.removeFirst(index)
    }
  }
}

/// Art blurred to colour once, on a small copy: blurring a whole TV screen in every frame of a fade drops frames.
enum ArtWash {
  static let size = CGSize(width: 192, height: 108)

  private static let radius: Float = 10
  private static let context = CIContext()
  private static let cache: NSCache<NSURL, CGImage> = {
    let cache = NSCache<NSURL, CGImage>()
    cache.countLimit = 60
    return cache
  }()

  static func image(for url: URL) async -> CGImage? {
    if let ready = cache.object(forKey: url as NSURL) { return ready }
    guard let source = try? await ImagePipeline.shared.image(for: url), !Task.isCancelled else { return nil }
    let wash = await Task.detached(priority: .userInitiated) { blurred(source) }.value
    if let wash { cache.setObject(wash, forKey: url as NSURL) }
    return wash
  }

  /// Fills `size` with the middle of the picture and blurs it; the edges stay opaque.
  static func blurred(_ source: CGImage) -> CGImage? {
    guard source.width > 0, source.height > 0 else { return nil }
    let scale = max(size.width / CGFloat(source.width), size.height / CGFloat(source.height))
    let small = CIImage(cgImage: source).transformed(by: CGAffineTransform(scaleX: scale, y: scale))
    let frame = CGRect(x: small.extent.midX - size.width / 2, y: small.extent.midY - size.height / 2,
                       width: size.width, height: size.height)
    let filter = CIFilter.gaussianBlur()
    filter.inputImage = small.cropped(to: frame).clampedToExtent()
    filter.radius = radius
    guard let output = filter.outputImage else { return nil }
    return context.createCGImage(output, from: frame.integral)
  }
}
