import SwiftUI
import XCTest
import KinoPubBackend
@testable import KinoPubUI

@MainActor
final class KinoPubUITests: XCTestCase {

  /// Renders a view off-screen; a non-nil image means the view hierarchy built without crashing.
  private func render<V: View>(_ view: V) -> CGImage? {
    let renderer = ImageRenderer(content: view.frame(width: 200, height: 300))
    return renderer.cgImage
  }

  func testPosterRendersLoadedAndAsPlaceholder() {
    XCTAssertNotNil(render(ContentItemView(mediaItem: MediaItem.mock(skeleton: false))))
    XCTAssertNotNil(render(ContentItemView(mediaItem: MediaItem.mock(skeleton: true))))
  }

  func testSkeletonModifierRendersBothStates() {
    XCTAssertNotNil(render(Text("Title").skeleton(enabled: true)))
    XCTAssertNotNil(render(Text("Title").skeleton(enabled: false)))
  }
}
