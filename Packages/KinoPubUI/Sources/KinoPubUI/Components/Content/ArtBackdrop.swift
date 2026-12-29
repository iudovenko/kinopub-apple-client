//
//  ArtBackdrop.swift
//  KinoPubUI
//
//  A whole screen behind a title (a TV, docs/specs/tvos-1.3.md §1): its art blurred to plain colour and dimmed until
//  grey text reads on it anywhere, so the page takes the title's mood. Another title's colours come up over the old
//  ones once they are ready, so the page never goes through black in between; with Reduce Motion they swap at once.
//

import CoreGraphics
import CoreImage
import CoreImage.CIFilterBuiltins
import SwiftUI

public struct ArtBackdrop: View {
  private let url: URL?

  /// The colours on screen; while they change, the old ones with the new ones coming up on top.
  @State private var layers: [Layer] = []
  @Environment(\.chromeMetrics) private var metrics
  @ReducesMotion private var reduceMotion: Bool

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
      }
      .clipped()
      .ignoresSafeArea()
      .allowsHitTesting(false)
      .accessibilityHidden(true)
      .task(id: url) { await show(url) }
  }

  /// Without art, or when it fails to load, what is on screen stays.
  private func show(_ url: URL?) async {
    let cap = metrics.focusedBackdropMaxLuminance ?? ArtWash.defaultMaxLuminance
    guard let url, layers.last?.url != url, let image = await ArtWash.image(for: url, maxLuminance: cap),
          !Task.isCancelled else { return }
    let layer = Layer(url: url, image: image)
    guard !reduceMotion else {
      var transaction = Transaction()
      transaction.disablesAnimations = true
      withTransaction(transaction) { layers = [layer] }
      return
    }
    withAnimation(.easeInOut(duration: Self.fade)) {
      layers.append(layer)
    } completion: {
      guard let index = layers.firstIndex(where: { $0.id == layer.id }) else { return }
      layers.removeFirst(index)
    }
  }
}

/// Art blurred to colour once, on a small copy (blurring a whole TV screen in every frame of a fade drops frames), and
/// dimmed so that `Color.KinoPub.subtitle` keeps 4.5:1 against every pixel of it.
enum ArtWash {
  static let size = CGSize(width: 192, height: 108)
  static let defaultMaxLuminance = 0.04
  /// WCAG AA for body text.
  static let minContrast = 4.5

  /// Grey text drawn over the backdrop: `white` of its colour (0…1, sRGB) at `alpha`.
  struct Ink: Sendable {
    let white: Double
    let alpha: Double
  }

  /// `Color.KinoPub.subtitle` on a TV as it is drawn: white at 50 % (127 / 255 over black on the simulator).
  static let subtitleInk = Ink(white: 1, alpha: 0.5)

  private static let radius: Float = 10
  private static let context = CIContext()
  private static let cache: NSCache<NSString, CGImage> = {
    let cache = NSCache<NSString, CGImage>()
    cache.countLimit = 60
    return cache
  }()

  static func image(for url: URL, maxLuminance: Double) async -> CGImage? {
    let key = "\(maxLuminance)|\(url.absoluteString)" as NSString
    if let ready = cache.object(forKey: key) { return ready }
    guard let source = try? await ImagePipeline.shared.image(for: url), !Task.isCancelled else { return nil }
    let wash = await Task.detached(priority: .userInitiated) {
      blurred(source).flatMap { capped($0, maxLuminance: maxLuminance) }
    }.value
    if let wash { cache.setObject(wash, forKey: key) }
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

  // MARK: Dimming

  /// The frame darkened evenly (in linear light, so its hues stay) until its brightest pixel is at most
  /// `maxLuminance` and `ink` keeps `minContrast` against every pixel. Never brightens. nil for an empty frame.
  static func capped(_ image: CGImage, maxLuminance: Double, ink: Ink = subtitleInk,
                     minContrast: Double = minContrast) -> CGImage? {
    let width = image.width, height = image.height
    guard width > 0, height > 0, let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
    var pixels = [UInt8](repeating: 0, count: width * height * 4)
    let info = CGImageAlphaInfo.premultipliedLast.rawValue
    let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
      guard let context = CGContext(data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8,
                                    bytesPerRow: width * 4, space: space, bitmapInfo: info) else { return false }
      context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
      return true
    }
    guard drawn, let dimmed = capped(pixels: pixels, width: width, height: height, maxLuminance: maxLuminance,
                                     ink: ink, minContrast: minContrast) else { return nil }
    guard let provider = CGDataProvider(data: Data(dimmed) as CFData) else { return nil }
    return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
                   space: space, bitmapInfo: CGBitmapInfo(rawValue: info), provider: provider, decode: nil,
                   shouldInterpolate: true, intent: .defaultIntent)
  }

  /// `capped` on RGBA bytes (sRGB, opaque), so it can be tested without images.
  static func capped(pixels: [UInt8], width: Int, height: Int, maxLuminance: Double, ink: Ink = subtitleInk,
                     minContrast: Double = minContrast) -> [UInt8]? {
    let count = width * height
    guard width > 0, height > 0, pixels.count >= count * 4 else { return nil }
    var linear = [Double](repeating: 0, count: count * 3)
    var brightest = 0.0
    for index in 0..<count {
      let r = linearTable[Int(pixels[index * 4])], g = linearTable[Int(pixels[index * 4 + 1])]
      let b = linearTable[Int(pixels[index * 4 + 2])]
      linear[index * 3] = r; linear[index * 3 + 1] = g; linear[index * 3 + 2] = b
      brightest = max(brightest, luminance(linearR: r, g: g, b: b))
    }
    guard brightest > 0 else { return pixels }
    let byLuminance = min(1, maxLuminance / brightest)

    /// The lowest contrast of `ink` over the frame darkened by `k`.
    func worstContrast(_ k: Double) -> Double {
      var worst = Double.infinity
      for index in 0..<count {
        let bg = (srgb(linear[index * 3] * k), srgb(linear[index * 3 + 1] * k), srgb(linear[index * 3 + 2] * k))
        worst = min(worst, contrast(ink: ink, over: bg))
        if worst < minContrast { return worst }
      }
      return worst
    }

    var k = byLuminance
    if worstContrast(k) < minContrast {
      // Darker reads better: the largest k that still reads.
      var low = 0.0, high = k
      for _ in 0..<16 {
        let mid = (low + high) / 2
        if worstContrast(mid) >= minContrast { low = mid } else { high = mid }
      }
      k = low
    }
    guard k < 1 else { return pixels }
    var out = pixels
    for index in 0..<count {
      for channel in 0..<3 {
        // Rounded down: the stored pixel is never brighter than the one measured.
        out[index * 4 + channel] = UInt8(max(0, min(255, (srgb(linear[index * 3 + channel] * k) * 255).rounded(.down))))
      }
    }
    return out
  }

  // MARK: Colour maths (WCAG 2)

  private static let linearTable: [Double] = (0...255).map { linearize(Double($0) / 255) }

  static func linearize(_ value: Double) -> Double {
    value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
  }

  static func srgb(_ value: Double) -> Double {
    value <= 0.0031308 ? value * 12.92 : 1.055 * pow(value, 1 / 2.4) - 0.055
  }

  static func luminance(linearR r: Double, g: Double, b: Double) -> Double {
    0.2126 * r + 0.7152 * g + 0.0722 * b
  }

  /// Relative luminance of an sRGB colour (0…1 channels).
  static func luminance(_ color: (Double, Double, Double)) -> Double {
    luminance(linearR: linearize(color.0), g: linearize(color.1), b: linearize(color.2))
  }

  /// Contrast of `ink` drawn over `background` (sRGB, 0…1 channels).
  static func contrast(ink: Ink, over background: (Double, Double, Double)) -> Double {
    let a = ink.alpha, w = ink.white * ink.alpha
    let text = (w + (1 - a) * background.0, w + (1 - a) * background.1, w + (1 - a) * background.2)
    let lt = luminance(text), lb = luminance(background)
    return (max(lt, lb) + 0.05) / (min(lt, lb) + 0.05)
  }
}
