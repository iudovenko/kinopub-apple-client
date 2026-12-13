//
//  LocalHLSServerTests.swift
//

import XCTest
@testable import KinoPubKit

final class LocalHLSServerTests: XCTestCase {

  private var root: URL!

  override func setUpWithError() throws {
    root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: root.appendingPathComponent("ep1/video"), withIntermediateDirectories: true)
    try Data("#EXTM3U\n".utf8).write(to: root.appendingPathComponent("ep1/master.m3u8"))
    try Data("0123456789".utf8).write(to: root.appendingPathComponent("ep1/video/00000.ts"))
    try Data("secret".utf8).write(to: root.deletingLastPathComponent().appendingPathComponent("\(root.lastPathComponent).secret"))
  }

  override func tearDown() {
    try? FileManager.default.removeItem(at: root)
    try? FileManager.default.removeItem(at: root.deletingLastPathComponent().appendingPathComponent("\(root.lastPathComponent).secret"))
    super.tearDown()
  }

  private func request(_ line: String, _ headers: String = "") -> LocalHLSServer.Response {
    LocalHLSServer.response(for: "\(line) HTTP/1.1\r\nHost: 127.0.0.1\(headers)", root: root)
  }

  private func header(_ response: LocalHLSServer.Response, _ name: String) -> String? {
    response.headers.first { $0.0 == name }?.1
  }

  func testServesFilesWithContentTypes() {
    let master = request("GET /ep1/master.m3u8")
    XCTAssertEqual(master.status, 200)
    XCTAssertEqual(String(decoding: master.body, as: UTF8.self), "#EXTM3U\n")
    XCTAssertEqual(header(master, "Content-Type"), "application/vnd.apple.mpegurl")
    XCTAssertEqual(header(request("GET /ep1/video/00000.ts"), "Content-Type"), "video/mp2t")
  }

  func testRanges() {
    let partial = request("GET /ep1/video/00000.ts", "\r\nRange: bytes=2-5")
    XCTAssertEqual(partial.status, 206)
    XCTAssertEqual(String(decoding: partial.body, as: UTF8.self), "2345")
    XCTAssertEqual(header(partial, "Content-Range"), "bytes 2-5/10")
    XCTAssertEqual(header(partial, "Content-Length"), "4")
    XCTAssertEqual(String(decoding: request("GET /ep1/video/00000.ts", "\r\nrange: bytes=-3").body, as: UTF8.self), "789")
    XCTAssertEqual(request("GET /ep1/video/00000.ts", "\r\nRange: bytes=50-").status, 416)
    XCTAssertEqual(LocalHLSServer.parseRange("bytes=8-100", size: 10), 8..<10)
  }

  func testHeadHasNoBody() {
    let head = request("HEAD /ep1/video/00000.ts")
    XCTAssertEqual(head.status, 200)
    XCTAssertTrue(head.body.isEmpty)
    XCTAssertEqual(header(head, "Content-Length"), "10")
  }

  func testNothingOutsideTheRootIsServed() {
    XCTAssertEqual(request("GET /../\(root.lastPathComponent).secret").status, 404)
    XCTAssertEqual(request("GET /ep1/%2E%2E/%2E%2E/\(root.lastPathComponent).secret").status, 404)
    XCTAssertEqual(request("GET /ep1/missing.ts").status, 404)
    XCTAssertEqual(request("POST /ep1/master.m3u8").status, 405)
  }

  func testServesOverLoopback() async throws {
    let server = LocalHLSServer(root: root)
    defer { server.stop() }
    let url = try XCTUnwrap(server.url(forRelativePath: "ep1/video/00000.ts"))
    XCTAssertEqual(url.host, "127.0.0.1")
    XCTAssertTrue(LocalHLSServer.isLocal(url))

    var rangeRequest = URLRequest(url: url)
    rangeRequest.setValue("bytes=0-3", forHTTPHeaderField: "Range")
    let session = URLSession(configuration: .ephemeral)
    let (data, response) = try await session.data(for: rangeRequest)
    XCTAssertEqual((response as? HTTPURLResponse)?.statusCode, 206)
    XCTAssertEqual(String(decoding: data, as: UTF8.self), "0123")

    let missing = try XCTUnwrap(server.url(forRelativePath: "ep1/nope.ts"))
    let (_, notFound) = try await session.data(from: missing)
    XCTAssertEqual((notFound as? HTTPURLResponse)?.statusCode, 404)
  }
}
