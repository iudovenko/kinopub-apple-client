//
//  StateSnapshotTests.swift
//  KinoPubSnapshotTests
//
//  Error, empty and toast states, and the sign-in QR code.
//

import KinoPubUI
import SwiftUI
import XCTest

@MainActor
final class StateSnapshotTests: XCTestCase {

  private func screen<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
    content()
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .background(Color.black)
      .snapshotEnvironment()
  }

  private var stateSize: CGSize {
    switch ComponentSnapshot.chrome {
    case .phone: CGSize(width: 390, height: 520)
    case .tv: CGSize(width: 1280, height: 720)
    default: CGSize(width: 700, height: 560)
    }
  }

  func testErrorState() {
    assertComponent(screen { ErrorStateView(message: "Error_Offline", secondaryTitle: "Error_OpenDownloads", secondaryAction: {}) {} },
                    size: stateSize, named: "error")
  }

  func testMessageState() {
    assertComponent(screen {
      MessageStateView(systemImage: "bookmark", title: "No bookmarks yet", message: "Bookmarks_Empty_Hint",
                       identifier: "state.empty")
    }, size: stateSize, named: "empty")
  }

  func testInlineErrorCard() {
    assertComponent(screen { InlineErrorCard(identifier: "inline.error") {}.padding(24) },
                    size: CGSize(width: stateSize.width, height: 260), named: "inline")
  }

  func testToast() {
    assertComponent(screen {
      VStack(spacing: 16) {
        ToastContentView(text: "Сервер не отвечает")
        ToastContentView(text: "Удалено из закладок", systemImage: "bookmark.slash", actionTitle: "Error_Retry") {}
      }
    }, size: CGSize(width: stateSize.width, height: 220), named: "toast")
  }

  func testActivationQR() {
    let side: CGFloat = ComponentSnapshot.chrome == .tv ? 320 : 200
    assertComponent(screen { ActivationQRView(url: URL(string: "https://kino.pub/device?code=ABCDE")!, size: side) },
                    size: CGSize(width: side + 80, height: side + 80), named: "qr")
  }
}
