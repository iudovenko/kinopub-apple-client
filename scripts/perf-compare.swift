#!/usr/bin/env swift
// Compares two performance labels (docs/specs/swiftui-review-round1.md, step 0.5).
// usage: swift scripts/perf-compare.swift docs/perf/round1/<before>.json docs/perf/round1/<after>.json
// Each file is {"runs": [<xcresulttool get test-results metrics>, …]}. Prints a markdown table: median [min–max]
// before and after, the change, and a verdict by the round's noise rule for times: a real difference is > 10 %
// between medians with ranges that do not overlap; anything else is noise. Never fails on numbers.
import Foundation

struct Key: Hashable, Comparable {
  let test: String, metric: String
  static func < (a: Key, b: Key) -> Bool { (a.test, a.metric) < (b.test, b.metric) }
}

func load(_ path: String) -> [Key: (unit: String, values: [Double])] {
  guard let data = FileManager.default.contents(atPath: path),
        let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
        let runs = root["runs"] as? [Any] else { fatalError("cannot read \(path)") }
  var result: [Key: (unit: String, values: [Double])] = [:]
  for run in runs {
    for test in (run as? [[String: Any]]) ?? [] {
      let name = (test["testIdentifier"] as? String ?? "?").replacingOccurrences(of: "PerformanceTests/", with: "")
      for testRun in (test["testRuns"] as? [[String: Any]]) ?? [] {
        for metric in (testRun["metrics"] as? [[String: Any]]) ?? [] {
          let key = Key(test: name, metric: metric["displayName"] as? String ?? "?")
          let values = (metric["measurements"] as? [Double]) ?? []
          result[key, default: (metric["unitOfMeasurement"] as? String ?? "", [])].values += values
        }
      }
    }
  }
  return result
}

func median(_ v: [Double]) -> Double {
  let s = v.sorted(); return s.isEmpty ? .nan : (s.count % 2 == 1 ? s[s.count / 2] : (s[s.count / 2 - 1] + s[s.count / 2]) / 2)
}
func fmt(_ x: Double) -> String { x.isNaN ? "—" : (abs(x) >= 100 ? String(format: "%.0f", x) : String(format: "%.3g", x)) }
func cell(_ v: [Double]) -> String { v.isEmpty ? "—" : "\(fmt(median(v))) [\(fmt(v.min()!))–\(fmt(v.max()!))]" }

let args = CommandLine.arguments
guard args.count == 3 else { print("usage: perf-compare.swift <before.json> <after.json>"); exit(2) }
let before = load(args[1]), after = load(args[2])
print("| Test | Metric | Unit | before | after | Δ median | Verdict |")
print("|---|---|---|---|---|---|---|")
for key in Set(before.keys).union(after.keys).sorted() {
  let b = before[key]?.values ?? [], a = after[key]?.values ?? []
  let unit = before[key]?.unit ?? after[key]?.unit ?? ""
  var delta = "—", verdict = "—"
  if !b.isEmpty, !a.isEmpty, median(b) != 0 {
    let change = (median(a) - median(b)) / median(b)
    delta = String(format: "%+.1f%%", change * 100)
    let apart = a.max()! < b.min()! || a.min()! > b.max()!
    verdict = abs(change) > 0.10 && apart ? (change < 0 ? "faster / less" : "slower / more") : "noise"
  }
  print("| \(key.test) | \(key.metric) | \(unit) | \(cell(b)) | \(cell(a)) | \(delta) | \(verdict) |")
}
