//
//  ArtWashTests.swift
//

import CoreGraphics
import XCTest
@testable import KinoPubUI

final class ArtWashTests: XCTestCase {

  /// A portrait poster fills the wide frame, keeps its colour and has no dark or clear edges.
  func testFillsTheFrameWithThePostersColour() throws {
    let wash = try XCTUnwrap(ArtWash.blurred(try solidRed(width: 400, height: 600)))
    XCTAssertEqual(CGFloat(wash.width), ArtWash.size.width, accuracy: 1)
    XCTAssertEqual(CGFloat(wash.height), ArtWash.size.height, accuracy: 1)
    for point in [CGPoint(x: 0, y: 0), CGPoint(x: wash.width - 1, y: wash.height - 1), CGPoint(x: wash.width / 2, y: wash.height / 2)] {
      let pixel = try pixel(of: wash, at: point)
      XCTAssertGreaterThan(pixel[0], 230); XCTAssertLessThan(pixel[1], 60); XCTAssertEqual(pixel[3], 255)
    }
  }

  private func solidRed(width: Int, height: Int) throws -> CGImage {
    let context = try XCTUnwrap(context(width: width, height: height))
    context.setFillColor(CGColor(srgbRed: 1, green: 0, blue: 0, alpha: 1))
    context.fill(CGRect(x: 0, y: 0, width: width, height: height))
    return try XCTUnwrap(context.makeImage())
  }

  private func pixel(of image: CGImage, at point: CGPoint) throws -> [UInt8] {
    let context = try XCTUnwrap(context(width: 1, height: 1))
    context.draw(image, in: CGRect(x: -point.x, y: -point.y, width: CGFloat(image.width), height: CGFloat(image.height)))
    let data = try XCTUnwrap(context.data).assumingMemoryBound(to: UInt8.self)
    return (0..<4).map { data[$0] }
  }

  private func context(width: Int, height: Int) -> CGContext? {
    CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
              space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
  }
}
