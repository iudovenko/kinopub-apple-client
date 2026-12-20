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
      // The app refreshes the access token at launch; asking before it is done uses the old, rejected token.
      try? await Task.sleep(for: .seconds(25))
      for shortcut in ["fresh", "hot", "popular"] {
        for type in ["movie", "serial"] {
          let t0 = Date()
          _ = await call("\(shortcut) \(type)", "/v1/items/\(shortcut)", ["type": type])
          out += String(format: "TIMING %@ %@ %.2fs\n\n", shortcut, type, Date().timeIntervalSince(t0))
        }
      }
      // Titles with «ё» in the lists the app filters locally (review step A: does a «е» query miss them?).
      func titles(_ json: JSON?) -> [String] {
        json?["items"]?.array.compactMap { if case .string(let t)? = $0["title"] { return t }; return nil } ?? []
      }
      let genres = titles(await call("genres", "/v1/genres", [:]))
      let countries = titles(await call("countries", "/v1/countries", [:]))
      var collections: [String] = []
      for page in 1...10 {
        let batch = titles(await call("collections page \(page)", "/v1/collections", ["sort": "-views", "page": page, "perpage": 50]))
        collections += batch
        if batch.isEmpty { break }
      }
      for (name, list) in [("genres", genres), ("countries", countries), ("collections", collections)] {
        let yo = list.filter { $0.contains("ё") || $0.contains("Ё") }
        out += "YO \(name): \(yo.count) of \(list.count): \(yo.joined(separator: " | "))\n"
      }
      let url = URL.documentsDirectory.appending(path: "api-probe.txt")
      try? out.write(to: url, atomically: true, encoding: .utf8)
      print("API-PROBE-DONE \(url.path)")
    }
  }
}
#endif
