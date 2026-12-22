//
//  FixtureImages.swift
//  KinoPubAppleClient
//
//  DEBUG, behind `-fixtureImages YES` (with `-seedFixtures`): posters and stills are generated from their URL
//  instead of being downloaded, so snapshot tests do not depend on the CDN or on what the device has cached
//  (docs/specs/snapshot-testing.md). The image cache moves to its own folder, emptied on every such launch.
//

import Foundation

/// `-snapshotHost YES` (DEBUG): the app is only the host of the component snapshot tests (KinoPubSnapshotTests):
/// its window stays black, no screen loads, no sign-in sheet or toast covers the components.
enum SnapshotHost {
  static var isOn: Bool {
    #if DEBUG
    UserDefaults.standard.bool(forKey: "snapshotHost")
    #else
    false
    #endif
  }
}

#if DEBUG
import CoreGraphics
import Foundation
import ImageIO
import KinoPubUI
import UniformTypeIdentifiers

enum FixtureImages {

  static var isOn: Bool { UserDefaults.standard.bool(forKey: "fixtureImages") }

  /// Before anything touches `ImagePipeline.shared`.
  static func installIfRequested() {
    guard isOn else { return }
    let name = "KinoPubImagesFixture"
    let fileManager = FileManager.default
    for directory in [FileManager.SearchPathDirectory.cachesDirectory, .applicationSupportDirectory] {
      let url = fileManager.urls(for: directory, in: .userDomainMask)[0].appendingPathComponent(name)
      try? fileManager.removeItem(at: url)
    }
    ImagePipeline.sharedDirectoryName = name
    URLProtocol.registerClass(FixtureImageProtocol.self)
  }

  /// A 2:3 poster or a 16:9 still (`/wide/` and episode thumbnails), coloured by a stable hash of the URL: a
  /// two-colour gradient, diagonal stripes and a disc whose place depends on the hash, so neighbours differ.
  static func png(for url: URL) -> Data? {
    let wide = url.path.contains("/wide/") || url.path.contains("thumb")
    let width = wide ? 640 : 400
    let height = wide ? 360 : 600
    var hash: UInt64 = 0xcbf29ce484222325   // FNV-1a: String.hashValue is seeded per launch
    for byte in url.absoluteString.utf8 { hash = (hash ^ UInt64(byte)) &* 0x100000001b3 }
    func component(_ shift: UInt64) -> CGFloat { CGFloat((hash >> shift) & 0xff) / 255 }
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
    let top = CGColor(colorSpace: space, components: [component(0) * 0.8, component(8) * 0.8, component(16) * 0.8, 1])!
    let bottom = CGColor(colorSpace: space, components: [component(24) * 0.5, component(32) * 0.5, component(40) * 0.5, 1])!
    let gradient = CGGradient(colorsSpace: space, colors: [top, bottom] as CFArray, locations: [0, 1])!
    context.drawLinearGradient(gradient, start: CGPoint(x: 0, y: CGFloat(height)), end: .zero, options: [])
    context.setStrokeColor(CGColor(colorSpace: space, components: [1, 1, 1, 0.12])!)
    context.setLineWidth(10)
    for offset in stride(from: -height, to: width, by: 48) {
      context.move(to: CGPoint(x: offset, y: 0))
      context.addLine(to: CGPoint(x: offset + height, y: height))
    }
    context.strokePath()
    let radius = CGFloat(min(width, height)) * 0.22
    let centre = CGPoint(x: CGFloat(width) * (0.25 + component(48) * 0.5), y: CGFloat(height) * (0.3 + component(56) * 0.4))
    context.setFillColor(CGColor(colorSpace: space, components: [1, 1, 1, 0.35])!)
    context.fillEllipse(in: CGRect(x: centre.x - radius, y: centre.y - radius, width: radius * 2, height: radius * 2))
    guard let image = context.makeImage() else { return nil }
    let data = NSMutableData()
    guard let destination = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil) else { return nil }
    CGImageDestinationAddImage(destination, image, nil)
    return CGImageDestinationFinalize(destination) ? data as Data : nil
  }
}

/// Answers image requests (the poster CDN and anything ending in an image extension) with `FixtureImages.png`.
final class FixtureImageProtocol: URLProtocol {

  override class func canInit(with request: URLRequest) -> Bool {
    guard let url = request.url else { return false }
    let ext = url.pathExtension.lowercased()
    return url.host?.hasSuffix("staticpop.net") == true || ["jpg", "jpeg", "png", "webp"].contains(ext)
  }

  override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

  override func startLoading() {
    guard let url = request.url, let data = FixtureImages.png(for: url),
          let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1",
                                         headerFields: ["Content-Type": "image/png"]) else {
      client?.urlProtocol(self, didFailWithError: URLError(.cannotDecodeContentData))
      return
    }
    client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
    client?.urlProtocol(self, didLoad: data)
    client?.urlProtocolDidFinishLoading(self)
  }

  override func stopLoading() {}
}
#endif
