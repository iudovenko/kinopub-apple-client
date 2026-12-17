// Generates the tvOS «App Icon & Top Shelf Image» brand assets from the iOS icon art (a black disc with a «p»).
// Run from the repo root: xcrun swift scripts/make-tvos-brand-assets.swift
//
// Layers: back — an opaque dark gradient with a hint of the accent green; front — the disc in white with the «p» cut
// out, so the back shows through it and the parallax reads. Top Shelf images: the same mark and «KinoPub».

import AppKit
import CoreGraphics
import CoreText
import Foundation
import ImageIO
import UniformTypeIdentifiers

let root = FileManager.default.currentDirectoryPath
let source = "\(root)/KinoPubAppleClient/Resources/Assets.xcassets/AppIcon.appiconset/1024.png"
let out = "\(root)/KinoPubAppleClient/Resources/Assets.xcassets/App Icon & Top Shelf Image.brandassets"

func loadImage(_ path: String) -> CGImage {
  let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil)!
  return CGImageSourceCreateImageAtIndex(src, 0, nil)!
}

/// The mark as an alpha mask: opaque where the disc is dark (the «p» and the corners stay clear).
func markMask(_ image: CGImage) -> CGImage {
  let w = image.width, h = image.height
  var pixels = [UInt8](repeating: 0, count: w * h * 4)
  let ctx = CGContext(data: &pixels, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
  ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
  var mask = [UInt8](repeating: 0, count: w * h * 4)
  for i in 0..<(w * h) {
    let r = Int(pixels[i * 4]), g = Int(pixels[i * 4 + 1]), b = Int(pixels[i * 4 + 2]), a = Int(pixels[i * 4 + 3])
    let luminance = a == 0 ? 255 : (r * 299 + g * 587 + b * 114) / 1000 * 255 / max(a, 1)
    let coverage = UInt8(max(0, min(255, (255 - luminance) * a / 255)))
    mask[i * 4] = coverage; mask[i * 4 + 1] = coverage; mask[i * 4 + 2] = coverage; mask[i * 4 + 3] = coverage
  }
  let mctx = CGContext(data: &mask, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                       space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
  return mctx.makeImage()!
}

let mark = markMask(loadImage(source))

func context(_ w: Int, _ h: Int, opaque: Bool) -> CGContext {
  CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: (opaque ? CGImageAlphaInfo.noneSkipLast : CGImageAlphaInfo.premultipliedLast).rawValue)!
}

func drawBackground(_ ctx: CGContext, _ w: Int, _ h: Int) {
  let colors = [CGColor(srgbRed: 0.13, green: 0.17, blue: 0.15, alpha: 1),
                CGColor(srgbRed: 0.04, green: 0.05, blue: 0.05, alpha: 1)] as CFArray
  let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors, locations: [0, 1])!
  ctx.drawLinearGradient(gradient, start: CGPoint(x: 0, y: CGFloat(h)), end: CGPoint(x: CGFloat(w), y: 0), options: [])
}

/// The mark in white, `size` tall, centred at `center`.
func drawMark(_ ctx: CGContext, center: CGPoint, size: CGFloat) {
  let rect = CGRect(x: center.x - size / 2, y: center.y - size / 2, width: size, height: size)
  ctx.saveGState()
  ctx.clip(to: rect, mask: mark)
  ctx.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1))
  ctx.fill(rect)
  ctx.restoreGState()
}

func write(_ image: CGImage, _ path: String) {
  try? FileManager.default.createDirectory(atPath: (path as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
  let dest = CGImageDestinationCreateWithURL(URL(fileURLWithPath: path) as CFURL, UTType.png.identifier as CFString, 1, nil)!
  CGImageDestinationAddImage(dest, image, nil)
  CGImageDestinationFinalize(dest)
}

func json(_ object: Any, _ path: String) {
  try? FileManager.default.createDirectory(atPath: (path as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
  let data = try! JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys])
  FileManager.default.createFile(atPath: path, contents: data)
}

let info: [String: Any] = ["author": "xcode", "version": 1]

/// One image stack (Back opaque, Front with the mark) at the given point size and scales.
func imageStack(_ name: String, width: Int, height: Int, scales: [Int]) {
  let dir = "\(out)/\(name).imagestack"
  json(["info": info, "layers": [["filename": "Front.imagestacklayer"], ["filename": "Back.imagestacklayer"]]], "\(dir)/Contents.json")
  for layer in ["Back", "Front"] {
    let ldir = "\(dir)/\(layer).imagestacklayer"
    json(["info": info], "\(ldir)/Contents.json")
    var images: [[String: Any]] = []
    for scale in scales {
      let w = width * scale, h = height * scale
      let ctx = context(w, h, opaque: layer == "Back")
      if layer == "Back" { drawBackground(ctx, w, h) } else {
        drawMark(ctx, center: CGPoint(x: CGFloat(w) / 2, y: CGFloat(h) / 2), size: CGFloat(h) * 0.72)
      }
      let file = "\(layer.lowercased())@\(scale)x.png"
      write(ctx.makeImage()!, "\(ldir)/Content.imageset/\(file)")
      images.append(["idiom": "tv", "filename": file, "scale": "\(scale)x"])
    }
    json(["info": info, "images": images], "\(ldir)/Content.imageset/Contents.json")
  }
}

/// A Top Shelf image: the mark and «KinoPub» on the background.
func topShelf(_ name: String, width: Int, height: Int) {
  let dir = "\(out)/\(name).imageset"
  var images: [[String: Any]] = []
  for scale in [1, 2] {
    let w = width * scale, h = height * scale
    let ctx = context(w, h, opaque: true)
    drawBackground(ctx, w, h)
    let markSize = CGFloat(h) * 0.34
    let font = CTFontCreateUIFontForLanguage(.emphasizedSystem, CGFloat(h) * 0.16, nil)!
    let text = NSAttributedString(string: "KinoPub", attributes: [
      NSAttributedString.Key(kCTFontAttributeName as String): font,
      NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1)])
    let line = CTLineCreateWithAttributedString(text)
    let textWidth = CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
    let gap = markSize * 0.35
    let total = markSize + gap + textWidth
    let startX = (CGFloat(w) - total) / 2
    drawMark(ctx, center: CGPoint(x: startX + markSize / 2, y: CGFloat(h) / 2), size: markSize)
    ctx.textPosition = CGPoint(x: startX + markSize + gap, y: CGFloat(h) / 2 - CGFloat(h) * 0.055)
    CTLineDraw(line, ctx)
    let file = "\(name.lowercased().replacingOccurrences(of: " ", with: "-"))@\(scale)x.png"
    write(ctx.makeImage()!, "\(dir)/\(file)")
    images.append(["idiom": "tv", "filename": file, "scale": "\(scale)x"])
  }
  json(["info": info, "images": images], "\(dir)/Contents.json")
}

try? FileManager.default.removeItem(atPath: out)
imageStack("App Icon", width: 400, height: 240, scales: [1, 2])
imageStack("App Icon - App Store", width: 1280, height: 768, scales: [1])
topShelf("Top Shelf Image", width: 1920, height: 720)
topShelf("Top Shelf Image Wide", width: 2320, height: 720)
json(["info": info, "assets": [
  ["filename": "App Icon - App Store.imagestack", "idiom": "tv", "role": "primary-app-icon", "size": "1280x768"],
  ["filename": "App Icon.imagestack", "idiom": "tv", "role": "primary-app-icon", "size": "400x240"],
  ["filename": "Top Shelf Image Wide.imageset", "idiom": "tv", "role": "top-shelf-image-wide", "size": "2320x720"],
  ["filename": "Top Shelf Image.imageset", "idiom": "tv", "role": "top-shelf-image", "size": "1920x720"]
]], "\(out)/Contents.json")
print("ok: \(out)")
