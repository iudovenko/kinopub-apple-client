//
//  VisualAssertions.swift
//  KinoPubAppleClientUITests
//
//  Invariant checks on screenshots ("not blank", "control is visible"). No reference images: the live backend
//  serves different posters every time, so pixel diffs would be flaky.
//

import XCTest
import CoreGraphics

extension XCTestCase {

  /// 8-bit grayscale brightness samples of an image on a coarse grid.
  private func brightness(of image: UIImage, grid: Int = 32) -> [Double] {
    guard let cg = image.cgImage else { return [] }
    var pixels = [UInt8](repeating: 0, count: grid * grid)
    guard let context = CGContext(data: &pixels, width: grid, height: grid, bitsPerComponent: 8, bytesPerRow: grid,
                                  space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return [] }
    context.interpolationQuality = .medium
    context.draw(cg, in: CGRect(x: 0, y: 0, width: grid, height: grid))
    return pixels.map(Double.init)
  }

  private func stdDev(_ values: [Double]) -> Double {
    guard !values.isEmpty else { return 0 }
    let mean = values.reduce(0, +) / Double(values.count)
    return (values.map { ($0 - mean) * ($0 - mean) }.reduce(0, +) / Double(values.count)).squareRoot()
  }

  private func percentile(_ values: [Double], _ p: Double) -> Double {
    guard !values.isEmpty else { return 0 }
    let sorted = values.sorted()
    return sorted[min(Int(Double(sorted.count - 1) * p), sorted.count - 1)]
  }

  /// A blank, single-colour or failed-to-render element has almost no brightness variation.
  func assertNotBlank(_ element: XCUIElement, minStdDev: Double = 12, name: String,
                      file: StaticString = #filePath, line: UInt = #line) {
    assertNotBlank(element.screenshot().image, minStdDev: minStdDev, name: name, file: file, line: line)
  }

  func assertNotBlank(_ image: UIImage, minStdDev: Double = 12, name: String,
                      file: StaticString = #filePath, line: UInt = #line) {
    let deviation = stdDev(brightness(of: image))
    XCTAssertGreaterThanOrEqual(deviation, minStdDev, "«\(name)» выглядит пустым (σ яркости \(Int(deviation)))", file: file, line: line)
  }

  /// The control exists, can be tapped, lies inside the window and stands out from its surroundings.
  func assertVisibleControl(_ element: XCUIElement, minContrast: Double = 40, name: String,
                            file: StaticString = #filePath, line: UInt = #line) {
    XCTAssertTrue(element.exists, "«\(name)»: нет элемента", file: file, line: line)
    guard element.exists else { return }
    XCTAssertTrue(element.isHittable, "«\(name)»: не нажимается", file: file, line: line)
    let frame = element.frame
    XCTAssertGreaterThan(frame.width, 8, "«\(name)»: нулевой размер", file: file, line: line)
    XCTAssertGreaterThan(frame.height, 8, "«\(name)»: нулевой размер", file: file, line: line)
    let values = brightness(of: element.screenshot().image, grid: 16)
    let contrast = percentile(values, 0.95) - percentile(values, 0.05)
    XCTAssertGreaterThanOrEqual(contrast, minContrast, "«\(name)»: не видно (контраст \(Int(contrast)))", file: file, line: line)
  }

  func attachScreenshot(_ name: String, of app: XCUIApplication) {
    let attachment = XCTAttachment(screenshot: app.screenshot())
    attachment.name = name
    attachment.lifetime = .keepAlways
    add(attachment)
  }
}
