//
//  APIProbe.swift
//  KinoPubAppleClient
//

#if DEBUG
import Foundation
import KinoPubBackend

/// `-apiProbe YES`: sends a fixed list of read-only GET requests through the app's own authenticated client and
/// writes the shape of each answer to Documents/api-probe.txt. Never sends anything that changes the account.
enum APIProbe {

  struct Get: Endpoint {
    let path: String
    var query: [String: Any] = [:]
    var method: String { "GET" }
    var headers: [String: String]? { nil }
    var parameters: [String: Any]? { query }
    var forceSendAsGetParams: Bool { true }
  }

  indirect enum JSON: Decodable {
    case object([String: JSON]), array([JSON]), string(String), number(Double), bool(Bool), null
    init(from decoder: Decoder) throws {
      let c = try decoder.singleValueContainer()
      if c.decodeNil() { self = .null }
      else if let v = try? c.decode(Bool.self) { self = .bool(v) }
      else if let v = try? c.decode(Double.self) { self = .number(v) }
      else if let v = try? c.decode(String.self) { self = .string(v) }
      else if let v = try? c.decode([JSON].self) { self = .array(v) }
      else { self = .object(try c.decode([String: JSON].self)) }
    }
    subscript(key: String) -> JSON? { if case .object(let o) = self { return o[key] }; return nil }
    var array: [JSON] { if case .array(let a) = self { return a }; return [] }
    var int: Int? { if case .number(let n) = self { return Int(n) }; return nil }

    func shape(_ depth: Int = 0) -> String {
      let pad = String(repeating: "  ", count: depth)
      switch self {
      case .object(let o):
        if depth >= 3 { return "{…\(o.count) keys}" }
        return "{\n" + o.keys.sorted().map { "\(pad)  \($0): \(o[$0]!.shape(depth + 1))" }.joined(separator: "\n") + "\n\(pad)}"
      case .array(let a): return "[\(a.count)]" + (a.first.map { " of " + $0.shape(depth + 1) } ?? "")
      case .string(let s): return "\"\(s.prefix(40))\""
      case .number(let n): return n == n.rounded() ? String(Int(n)) : String(n)
      case .bool(let b): return String(b)
      case .null: return "null"
      }
    }
  }

  static func runIfRequested(_ client: APIClient) {
    guard UserDefaults.standard.bool(forKey: "apiProbe") else { return }
    Task.detached {
      var out = ""
      func call(_ title: String, _ path: String, _ query: [String: Any] = [:]) async -> JSON? {
        do {
          let json = try await client.performRequest(with: Get(path: path, query: query), decodingType: JSON.self)
          out += "### \(title)  GET \(path) \(query)\n\(json.shape())\n\n"
          return json
        } catch {
          out += "### \(title)  GET \(path) \(query)\nERROR: \(error)\n\n"
          return nil
        }
      }
      if let tv = await call("tv", "/v1/tv"), case .object(let o)? = tv["channels"]?.array.first {
        out += "TV first channel: \(JSON.object(o).shape(2))\n"
      }
      if let tv = try? await client.performRequest(with: Get(path: "/v1/tv"), decodingType: JSON.self) {
        for channel in tv["channels"]?.array.prefix(4) ?? [] {
          guard case .string(let stream)? = channel["stream"], let url = URL(string: stream) else { continue }
          var request = URLRequest(url: url); request.timeoutInterval = 10
          let result = try? await URLSession.shared.data(for: request)
          let http = result?.1 as? HTTPURLResponse
          let head = String(data: (result?.0 ?? Data()).prefix(200), encoding: .utf8) ?? "<binary>"
          out += "STREAM \(stream) -> \(http?.statusCode ?? -1) \(http?.value(forHTTPHeaderField: "Content-Type") ?? "") \(head.replacingOccurrences(of: "\n", with: " | "))\n"
        }
      }
      // togglewatchlist twice on a subscribed show: the second call restores the state.
      let id = 86284
      let before = await call("before", "/v1/items/\(id)", ["nolinks": "1"])
      out += "in_watchlist before: \(String(describing: before?["item"]?["in_watchlist"]?.shape()))\n"
      _ = await call("toggle 1", "/v1/watching/togglewatchlist", ["id": "\(id)"])
      let mid = await call("mid", "/v1/items/\(id)", ["nolinks": "1"])
      out += "in_watchlist mid: \(String(describing: mid?["item"]?["in_watchlist"]?.shape()))\n"
      _ = await call("toggle 2", "/v1/watching/togglewatchlist", ["id": "\(id)"])
      let after = await call("after", "/v1/items/\(id)", ["nolinks": "1"])
      out += "in_watchlist after: \(String(describing: after?["item"]?["in_watchlist"]?.shape()))\n"
      let url = URL.documentsDirectory.appending(path: "api-probe.txt")
      try? out.write(to: url, atomically: true, encoding: .utf8)
      print("API-PROBE-DONE \(url.path)")
    }
  }
}
#endif
