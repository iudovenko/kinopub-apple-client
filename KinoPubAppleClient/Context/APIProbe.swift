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
      func timed(_ title: String, _ path: String, _ query: [String: Any] = [:]) async -> JSON? {
        let t0 = Date()
        let r = try? await client.performRequest(with: Get(path: path, query: query), decodingType: JSON.self)
        out += String(format: "TIMING %@ %@ -> %.2fs %@\n", title, path, Date().timeIntervalSince(t0), r == nil ? "FAILED" : "ok")
        return r
      }
      let list = await call("collections by views", "/v1/collections", ["sort": "-views", "perpage": "20"])
      var titles: [String] = []
      for c in list?["items"]?.array ?? [] { if case .string(let t)? = c["title"] { titles.append(t) } }
      out += "COLLECTION TITLES: \(titles.joined(separator: " | "))\n\n"
      _ = await call("title filter новогод", "/v1/collections", ["title": "новогод"])
      _ = await call("title filter рождеств", "/v1/collections", ["title": "рождеств"])
      if let first = list?["items"]?.array.first, let id = first["id"]?.int {
        _ = await call("collection items", "/v1/collections/view", ["id": "\(id)"])
        _ = await call("collection items page 2", "/v1/collections/view", ["id": "\(id)", "page": "2"])
      }
      _ = await call("hot", "/v1/items/hot", [:])
      _ = await call("popular no type", "/v1/items/popular", [:])
      _ = await call("top of year", "/v1/items", ["year": "2025", "sort": "rating-", "perpage": "20"])
      let url = URL.documentsDirectory.appending(path: "api-probe.txt")
      try? out.write(to: url, atomically: true, encoding: .utf8)
      print("API-PROBE-DONE \(url.path)")
    }
  }
}
#endif
