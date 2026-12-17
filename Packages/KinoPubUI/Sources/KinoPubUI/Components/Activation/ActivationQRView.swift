//
//  ActivationQRView.swift
//  KinoPubUI
//
//  A QR code of the activation link: dark modules on a white card (the theme is dark; scanners want contrast).
//

import SwiftUI
import CoreImage
import CoreImage.CIFilterBuiltins

public enum QRCode {
  /// The code as a crisp image, `scale` pixels a module (no quiet zone: the card around it is the quiet zone).
  public static func cgImage(for text: String, scale: CGFloat = 12) -> CGImage? {
    let filter = CIFilter.qrCodeGenerator()
    filter.message = Data(text.utf8)
    filter.correctionLevel = "M"
    guard let output = filter.outputImage else { return nil }
    let scaled = output.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
    return CIContext().createCGImage(scaled, from: scaled.extent)
  }
}

public struct ActivationQRView: View {
  private let image: CGImage?
  private let size: CGFloat

  /// Made once: the screen redraws every second for the countdown.
  public init(url: URL, size: CGFloat) {
    self.image = QRCode.cgImage(for: url.absoluteString)
    self.size = size
  }

  public var body: some View {
    Group {
      if let image {
        Image(decorative: image, scale: 1)
          .interpolation(.none)
          .resizable()
          .scaledToFit()
      }
    }
    .padding(size * 0.07)
    .frame(width: size, height: size)
    .background(Color.white, in: RoundedRectangle(cornerRadius: size * 0.06, style: .continuous))
    .accessibilityElement()
    .accessibilityLabel(Text("Auth_QR"))
    .accessibilityIdentifier("auth.qr")
  }
}
