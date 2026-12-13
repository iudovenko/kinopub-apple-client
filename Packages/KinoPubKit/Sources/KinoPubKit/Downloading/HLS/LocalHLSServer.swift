//
//  LocalHLSServer.swift
//
//  AVFoundation does not play HLS playlists from `file://` URLs (the item stays `.unknown` forever), and an
//  AVAssetResourceLoader can serve playlists but not segments. So downloaded streams are served from a tiny
//  read-only HTTP server bound to 127.0.0.1: http://127.0.0.1:<port>/<id>/master.m3u8.
//

import Foundation
import OSLog
import KinoPubLogging

public final class LocalHLSServer: @unchecked Sendable {

  /// Serves Documents/Downloads.
  public static let shared = LocalHLSServer(
    root: FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("Downloads"))

  /// A fixed port keeps URLs stable across restarts of the listener; another one is used only when it is taken.
  static let preferredPort: UInt16 = 52_871

  let root: URL
  private let queue = DispatchQueue(label: "com.kinopub.localHLSServer")
  private let clients = DispatchQueue(label: "com.kinopub.localHLSServer.clients", attributes: .concurrent)
  // State below is only touched on `queue`. Plain BSD sockets are used on purpose: `NWListener` reports `.ready`
  // on the iOS Simulator but never delivers connections there.
  private var source: DispatchSourceRead?
  private var port: UInt16?

  init(root: URL) {
    self.root = root.standardizedFileURL
  }

  /// Starts listening, or restarts when the socket was lost (e.g. reclaimed while the app was suspended).
  /// Cheap when already running; call it early, e.g. at app start.
  public func start() {
    _ = queue.sync { startLocked() }
  }

  /// The loopback URL of a file in the served directory, e.g. "<id>/master.m3u8"; `nil` when the server could
  /// not start.
  public func url(forRelativePath path: String) -> URL? {
    guard let port = queue.sync(execute: { startLocked() }) else {
      Logger.kit.error("[PLAYBACK] local server is not ready")
      return nil
    }
    var components = URLComponents()
    components.scheme = "http"
    components.host = "127.0.0.1"
    components.port = Int(port)
    components.path = "/" + path
    return components.url
  }

  /// `true` for URLs served by this server (the player treats them as local files).
  public static func isLocal(_ url: URL?) -> Bool {
    url?.host == "127.0.0.1"
  }

  public func stop() {
    queue.sync { teardown() }
  }

  // MARK: - Listener (queue)

  @discardableResult
  private func startLocked() -> UInt16? {
    if let port, source != nil, Self.isAccepting(port: port) { return port }
    teardown()
    guard let (fd, bound) = Self.openListener(on: Self.preferredPort) ?? Self.openListener(on: 0) else {
      Logger.kit.error("[PLAYBACK] could not open the local server socket")
      return nil
    }
    let source = DispatchSource.makeReadSource(fileDescriptor: fd, queue: queue)
    source.setEventHandler { [weak self] in self?.acceptPending(on: fd) }
    source.setCancelHandler { close(fd) }
    source.resume()
    self.source = source
    self.port = bound
    return bound
  }

  private func teardown() {
    source?.cancel()
    source = nil
    port = nil
  }

  private func acceptPending(on listener: Int32) {
    while true {
      let client = accept(listener, nil, nil)
      if client < 0 { return }   // non-blocking: EWOULDBLOCK once the backlog is drained
      _ = fcntl(client, F_SETFL, 0)   // accepted sockets inherit O_NONBLOCK; the client I/O below blocks (with timeouts)
      var yes: Int32 = 1
      setsockopt(client, SOL_SOCKET, SO_NOSIGPIPE, &yes, socklen_t(MemoryLayout<Int32>.size))
      var timeout = timeval(tv_sec: 10, tv_usec: 0)
      setsockopt(client, SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))
      setsockopt(client, SOL_SOCKET, SO_SNDTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))
      clients.async { [root] in Self.serve(client, root: root) }
    }
  }

  /// Opens a non-blocking listening socket on 127.0.0.1 (`port` 0 = any free port).
  private static func openListener(on port: UInt16) -> (Int32, UInt16)? {
    let fd = socket(AF_INET, SOCK_STREAM, 0)
    guard fd >= 0 else { return nil }
    var yes: Int32 = 1
    setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &yes, socklen_t(MemoryLayout<Int32>.size))
    var address = sockaddr_in()
    address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
    address.sin_family = sa_family_t(AF_INET)
    address.sin_port = port.bigEndian
    address.sin_addr = in_addr(s_addr: inet_addr("127.0.0.1"))
    let bound = withUnsafePointer(to: &address) {
      $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) }
    }
    guard bound == 0, Darwin.listen(fd, 16) == 0, fcntl(fd, F_SETFL, O_NONBLOCK) == 0 else {
      close(fd)
      return nil
    }
    var actual = sockaddr_in()
    var length = socklen_t(MemoryLayout<sockaddr_in>.size)
    let named = withUnsafeMutablePointer(to: &actual) {
      $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { getsockname(fd, $0, &length) }
    }
    guard named == 0 else { close(fd); return nil }
    return (fd, UInt16(bigEndian: actual.sin_port))
  }

  /// Liveness probe: a connect to a healthy loopback listener succeeds immediately.
  private static func isAccepting(port: UInt16) -> Bool {
    let fd = socket(AF_INET, SOCK_STREAM, 0)
    guard fd >= 0 else { return false }
    defer { close(fd) }
    var address = sockaddr_in()
    address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
    address.sin_family = sa_family_t(AF_INET)
    address.sin_port = port.bigEndian
    address.sin_addr = in_addr(s_addr: inet_addr("127.0.0.1"))
    return withUnsafePointer(to: &address) {
      $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { connect(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) }
    } == 0
  }

  // MARK: - HTTP (clients queue, blocking I/O with timeouts)

  private static func serve(_ client: Int32, root: URL) {
    defer { close(client) }
    var request = Data()
    var buffer = [UInt8](repeating: 0, count: 8 * 1024)
    let terminator = Data("\r\n\r\n".utf8)
    while request.range(of: terminator) == nil {
      let count = recv(client, &buffer, buffer.count, 0)
      guard count > 0, request.count < 64 * 1024 else { return }
      request.append(contentsOf: buffer[..<count])
    }
    let end = request.range(of: terminator)!.lowerBound
    let response = Self.response(for: String(decoding: request[..<end], as: UTF8.self), root: root)
    var head = "HTTP/1.1 \(response.status) \(response.reason)\r\n"
    for (name, value) in response.headers { head += "\(name): \(value)\r\n" }
    head += "Connection: close\r\n\r\n"
    write(Data(head.utf8), to: client)
    write(response.body, to: client)
  }

  private static func write(_ data: Data, to client: Int32) {
    data.withUnsafeBytes { raw in
      var offset = 0
      while offset < raw.count {
        let sent = Darwin.send(client, raw.baseAddress! + offset, raw.count - offset, 0)
        if sent <= 0 { return }
        offset += sent
      }
    }
  }

  struct Response {
    var status: Int
    var reason: String
    var headers: [(String, String)] = []
    var body = Data()
  }

  /// Pure request handling (unit-tested): GET / HEAD of files under `root`, with `Range` support.
  static func response(for header: String, root: URL) -> Response {
    let lines = header.components(separatedBy: "\r\n")
    let requestLine = lines.first?.split(separator: " ") ?? []
    guard requestLine.count >= 2, ["GET", "HEAD"].contains(requestLine[0]) else {
      return Response(status: 405, reason: "Method Not Allowed", headers: [("Content-Length", "0")])
    }
    let isHead = requestLine[0] == "HEAD"
    let rawPath = String(requestLine[1]).split(separator: "?").first.map(String.init) ?? ""
    guard let path = rawPath.removingPercentEncoding, !path.split(separator: "/").contains(".."),
          case let file = root.appendingPathComponent(path).standardizedFileURL,
          file.path.hasPrefix(root.path + "/"),
          let data = try? Data(contentsOf: file, options: .alwaysMapped) else {
      return Response(status: 404, reason: "Not Found", headers: [("Content-Length", "0")])
    }

    var headers = [("Content-Type", contentType(for: file.pathExtension)), ("Accept-Ranges", "bytes")]
    let size = data.count
    var range = 0..<size
    var status = (200, "OK")
    let rangeHeader = lines.dropFirst().first { $0.lowercased().hasPrefix("range:") }
    if let rangeHeader {
      guard let requested = parseRange(String(rangeHeader.dropFirst("range:".count)), size: size) else {
        return Response(status: 416, reason: "Range Not Satisfiable",
                        headers: [("Content-Range", "bytes */\(size)"), ("Content-Length", "0")])
      }
      range = requested
      status = (206, "Partial Content")
      headers.append(("Content-Range", "bytes \(range.lowerBound)-\(range.upperBound - 1)/\(size)"))
    }
    headers.append(("Content-Length", "\(range.count)"))
    return Response(status: status.0, reason: status.1, headers: headers, body: isHead ? Data() : data.subdata(in: range))
  }

  /// "bytes=0-99", "bytes=100-", "bytes=-50" -> half-open range; nil when unsatisfiable.
  static func parseRange(_ value: String, size: Int) -> Range<Int>? {
    let spec = value.trimmingCharacters(in: .whitespaces)
    guard spec.hasPrefix("bytes="), size > 0 else { return nil }
    let parts = spec.dropFirst("bytes=".count).split(separator: ",")[0].split(separator: "-", omittingEmptySubsequences: false)
    guard parts.count == 2 else { return nil }
    let start = Int(parts[0].trimmingCharacters(in: .whitespaces))
    let end = Int(parts[1].trimmingCharacters(in: .whitespaces))
    switch (start, end) {
    case let (start?, end?) where start <= end && start < size: return start..<min(end + 1, size)
    case let (start?, nil) where start < size: return start..<size
    case let (nil, suffix?) where suffix > 0: return max(size - suffix, 0)..<size
    default: return nil
    }
  }

  static func contentType(for ext: String) -> String {
    switch ext.lowercased() {
    case "m3u8": return "application/vnd.apple.mpegurl"
    case "ts": return "video/mp2t"
    case "aac": return "audio/aac"
    case "vtt", "webvtt": return "text/vtt"
    case "mp4", "m4s", "m4v": return "video/mp4"
    case "m4a": return "audio/mp4"
    default: return "application/octet-stream"
    }
  }
}
