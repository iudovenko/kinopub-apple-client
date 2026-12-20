//
//  FilterChipSnapshotTests.swift
//  KinoPubSnapshotTests
//
//  Spike: a glass component (filter chips, inactive and accent-tinted) over a busy background, so a missing glass
//  layer shows up as a difference.
//

import KinoPubUI
import SwiftUI
import XCTest

@MainActor
final class FilterChipSnapshotTests: XCTestCase {

  private var backdrop: some View {
    LinearGradient(colors: [.purple, .orange, .teal], startPoint: .topLeading, endPoint: .bottomTrailing)
      .overlay {
        HStack(spacing: 12) {
          ForEach(0..<12) { _ in Rectangle().fill(.white.opacity(0.35)).frame(width: 6) }
        }
      }
  }

  func testChips() {
    let chips = HStack(spacing: 12) {
      FilterChipLabel(title: "Filter_Genre", value: nil, isActive: false)
      FilterChipLabel(title: "Filter_Genre", value: Text(verbatim: "Драма"), isActive: true)
      FilterChipLabel(title: "Filter_Quality", value: nil, systemImage: "sparkles.tv", isActive: false)
    }
    .padding(24)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(backdrop)
    assertComponent(chips, size: CGSize(width: 520, height: 110), named: "chips")
  }
}
