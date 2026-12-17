//
//  AuthView.swift
//  KinoPubAppleClient
//
//  Created by Kirill Kunst on 24.07.2023.
//
import SwiftUI
import KinoPubUI

struct AuthView: View {
  
  @State var modelHolder: LazyModel<AuthModel>
  private var model: AuthModel { modelHolder.value }
  @Environment(ErrorHandler.self) var errorHandler: ErrorHandler
  @Environment(\.dismiss) var dismiss
  @Environment(\.openURL) private var openURL
  @Environment(\.chromeMetrics) private var metrics
  
  init(model: @autoclosure @escaping () -> AuthModel) {
    _modelHolder = State(wrappedValue: LazyModel(model))
  }
  
  var body: some View {
    @Bindable var errorHandler = errorHandler
    ZStack {
      Color.KinoPub.background.edgesIgnoringSafeArea(.all)
      VStack(spacing: metrics.activationSpacing) {
        titleView
        codeBlock
        if !metrics.activationOpensLink { status }
        buttons
      }
      .padding(EdgeInsets.init(top: 0, leading: metrics.activationInset, bottom: 0, trailing: metrics.activationInset))
    }
    .interactiveDismissDisabled(true)
    .keepsOnBack()
    // A container: the code, the QR and the buttons keep their own identifiers.
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier("auth.screen")
    .task {
      model.fetchDeviceCode()
    }
    .onDisappear { model.stop() }
    .onChange(of: model.close, initial: true) { _, shouldClose in
      if shouldClose {
        dismiss()
      }
    }
    .handleError(state: $errorHandler.state)
  }
  
  var titleView: some View {
    VStack(spacing: 20) {
      Text("Auth_CodeActivationTitle")
        .font(.system(size: metrics.activationTitleSize, weight: Font.Weight.semibold))
        .frame(alignment: .leading)
        .foregroundColor(Color.KinoPub.text)
      // A TV cannot open the site itself: the text says where to go and that the screen updates on its own.
      Text(metrics.activationOpensLink ? "Auth_CodeActivationText" : "Auth_CodeActivationText_TV")
        .lineLimit(nil)
        .font(.system(size: metrics.activationTextSize, weight: Font.Weight.regular))
        .foregroundColor(Color.KinoPub.text)
        .multilineTextAlignment(.center)
        .padding(.top, 16)
    }
    .background(Color.KinoPub.background)
    .fixedSize(horizontal: false, vertical: true)
  }

  /// The code, and beside it the QR code of the link where the screen has one (a TV).
  @ViewBuilder
  var codeBlock: some View {
    if let qrSize = metrics.activationQRSize, let url = model.qrURL {
      HStack(spacing: 80) {
        deviceCodeView
        VStack(spacing: 16) {
          ActivationQRView(url: url, size: qrSize)
          Text("Auth_ScanQR")
            .font(.system(size: metrics.activationTextSize * 0.8))
            .foregroundColor(Color.KinoPub.subtitle)
        }
      }
    } else {
      deviceCodeView
    }
  }
  
  var deviceCodeView: some View {
    VStack(spacing: 5) {
      Text(model.deviceCode)
        .font(.system(size: metrics.activationCodeSize, weight: Font.Weight.bold,
                      design: metrics.activationCodeMonospaced ? .monospaced : .default))
        .foregroundColor(Color.KinoPub.text)
        .frame(minHeight: metrics.activationCodeHeight, idealHeight: metrics.activationCodeHeight,
               maxHeight: metrics.activationCodeHeight)
        .accessibilityIdentifier("auth.code")
      Text("Auth_DeviceCode")
        .foregroundColor(Color.KinoPub.text)
        .font(.system(size: metrics.activationTextSize, weight: Font.Weight.regular))
      if !metrics.activationOpensLink, !model.displayURL.isEmpty {
        Text(verbatim: model.displayURL)
          .font(.system(size: metrics.activationTextSize, weight: .semibold))
          .foregroundColor(Color.KinoPub.text)
          .padding(.top, 12)
          .accessibilityIdentifier("auth.url")
      }
    }
    .fixedSize(horizontal: false, vertical: true)
  }

  /// Waiting for the site, with the time the code has left; or that it ran out.
  @ViewBuilder
  var status: some View {
    switch model.phase {
    case .fetching:
      ProgressView()
    case .waiting(let expiresAt):
      TimelineView(.periodic(from: .now, by: 1)) { context in
        Text("Auth_Waiting \(ActivationCountdown.text(ActivationCountdown.remaining(until: expiresAt, now: context.date)))")
          .font(.system(size: metrics.activationTextSize * 0.85))
          .foregroundColor(Color.KinoPub.subtitle)
          .monospacedDigit()
          .accessibilityIdentifier("auth.status")
      }
    case .expired:
      Text("Auth_CodeExpired")
        .font(.system(size: metrics.activationTextSize * 0.85))
        .foregroundColor(Color.KinoPub.text)
        .accessibilityIdentifier("auth.status")
    }
  }

  @ViewBuilder
  var buttons: some View {
    if metrics.activationOpensLink, model.phase != .expired {
      Button("Auth_Activate", action: { if let url = model.activationURL { openURL(url) } })
        .outlinedActionButton()
        .accessibilityIdentifier("auth.activate")
    }
    if model.phase == .expired || !metrics.activationOpensLink {
      Button("Auth_GetNewCode", action: { model.requestNewCode() })
        .outlinedActionButton()
        .accessibilityIdentifier("auth.newCode")
    }
  }
}
