import XCTest
import CoreGraphics
@testable import KinoPubUI

/// The TV's backdrop of the focused title is dark enough for grey text anywhere on it (docs/specs/tvos-1.3.md §1).
final class ArtWashTests: XCTestCase {
  private let width = 192, height = 108

  private func frame(_ r: UInt8, _ g: UInt8, _ b: UInt8) -> [UInt8] {
    (0..<(width * height)).flatMap { _ in [r, g, b, 255] }
  }

  /// Brightest luminance and the lowest subtitle contrast over stored bytes, measured from the bytes themselves.
  private func measure(_ pixels: [UInt8]) -> (luminance: Double, contrast: Double) {
    var brightest = 0.0, worst = Double.infinity
    for index in 0..<(pixels.count / 4) {
      let color = (Double(pixels[index * 4]) / 255, Double(pixels[index * 4 + 1]) / 255, Double(pixels[index * 4 + 2]) / 255)
      brightest = max(brightest, ArtWash.luminance(color))
      worst = min(worst, ArtWash.contrast(ink: ArtWash.subtitleInk, over: color))
    }
    return (brightest, worst)
  }

  func testWhiteFrameIsDimmedBelowTheCapAndReadable() throws {
    let out = try XCTUnwrap(ArtWash.capped(pixels: frame(255, 255, 255), width: width, height: height, maxLuminance: 0.04))
    let measured = measure(out)
    XCTAssertLessThanOrEqual(measured.luminance, 0.04)
    XCTAssertGreaterThanOrEqual(measured.contrast, 4.5)
    XCTAssertGreaterThan(out[0], 0, "Dimmed, not black")
  }

  /// Saturated blue and purple need a darker frame than grey for the same contrast; the lime fixture poster is the
  /// lightest of the fixtures.
  func testColouredFramesStayReadable() throws {
    for (r, g, b) in [(190, 230, 60), (0, 0, 255), (140, 50, 240), (255, 0, 0), (40, 200, 90)] as [(UInt8, UInt8, UInt8)] {
      let out = try XCTUnwrap(ArtWash.capped(pixels: frame(r, g, b), width: width, height: height, maxLuminance: 0.04))
      let measured = measure(out)
      XCTAssertLessThanOrEqual(measured.luminance, 0.04, "\(r),\(g),\(b)")
      XCTAssertGreaterThanOrEqual(measured.contrast, 4.5, "\(r),\(g),\(b)")
      XCTAssertGreaterThan(Int(out[0]) + Int(out[1]) + Int(out[2]), 0, "\(r),\(g),\(b): dimmed, not black")
    }
  }

  /// A frame with a bright corner: the whole frame is dimmed by the same factor, so its hues stay.
  func testMixedFrameIsDimmedEvenly() throws {
    var pixels = frame(60, 20, 20)
    pixels[0] = 255; pixels[1] = 255; pixels[2] = 255
    let out = try XCTUnwrap(ArtWash.capped(pixels: pixels, width: width, height: height, maxLuminance: 0.04))
    XCTAssertGreaterThanOrEqual(measure(out).contrast, 4.5)
    XCTAssertGreaterThan(out[4], out[5], "Red stays red")
  }

  func testDarkFrameIsNotBrightened() throws {
    let pixels = frame(12, 10, 14)
    XCTAssertEqual(ArtWash.capped(pixels: pixels, width: width, height: height, maxLuminance: 0.04), pixels)
    let black = frame(0, 0, 0)
    XCTAssertEqual(ArtWash.capped(pixels: black, width: width, height: height, maxLuminance: 0.04), black)
  }

  func testEmptyFrameGivesNil() {
    XCTAssertNil(ArtWash.capped(pixels: [], width: 0, height: 0, maxLuminance: 0.04))
    XCTAssertNil(ArtWash.capped(pixels: [255, 255, 255, 255], width: 2, height: 2, maxLuminance: 0.04))
  }

  /// The image path the backdrop takes: a white picture comes back within the cap.
  func testCGImageIsCapped() throws {
    let space = try XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB))
    let context = try XCTUnwrap(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                          space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    context.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1))
    context.fill(CGRect(x: 0, y: 0, width: width, height: height))
    let white = try XCTUnwrap(context.makeImage())
    let capped = try XCTUnwrap(ArtWash.capped(white, maxLuminance: 0.04))
    XCTAssertEqual(capped.width, width)
    var bytes = [UInt8](repeating: 0, count: width * height * 4)
    let reader = try XCTUnwrap(CGContext(data: &bytes, width: width, height: height, bitsPerComponent: 8,
                                         bytesPerRow: width * 4, space: space,
                                         bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    reader.draw(capped, in: CGRect(x: 0, y: 0, width: width, height: height))
    let measured = measure(bytes)
    XCTAssertLessThanOrEqual(measured.luminance, 0.04)
    XCTAssertGreaterThanOrEqual(measured.contrast, 4.5)
  }

  /// The ink is what a TV draws for `Color.KinoPub.subtitle`: over black it reads well above AA.
  func testSubtitleInkOverBlack() {
    XCTAssertGreaterThan(ArtWash.contrast(ink: ArtWash.subtitleInk, over: (0, 0, 0)), 5)
  }
}
