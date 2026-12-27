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
  @Environment(AuthState.self) private var authState
  @Environment(\.dismiss) var dismiss
  @Environment(\.openURL) private var openURL
  @Environment(\.chromeMetrics) private var metrics
  /// «Скопировано» for two seconds after a copy; the count drives the haptic.
  @State private var codeCopied = false
  @State private var copyCount = 0
  
  init(model: @autoclosure @escaping () -> AuthModel) {
    _modelHolder = State(wrappedValue: LazyModel(model))
  }
  
  var body: some View {
    @Bindable var errorHandler = errorHandler
    ZStack {
      PageBackground()
      if metrics.showsArtHeaders {
        // A phone on its side has no room for all of it.
        ViewThatFits(in: .vertical) {
          activation
          ScrollView { activation.padding(.vertical, 24) }
            .scrollIndicators(.never)
        }
      } else {
        activation
      }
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
  
  private var activation: some View {
    VStack(spacing: metrics.activationSpacing) {
      if metrics.showsArtHeaders { AppLogo(size: 96) }
      titleView
      codeBlock
      if showsStatus { status }
      buttons
    }
    .padding(.horizontal, metrics.activationInset)
  }

  private var showsStatus: Bool { !metrics.activationOpensLink || metrics.showsArtHeaders }

  var titleView: some View {
    VStack(spacing: metrics.showsArtHeaders ? 10 : 20) {
      // The stored session stopped working: say why the code is asked for again.
      if authState.sessionExpired {
        Label("Auth_SessionExpired", systemImage: "person.crop.circle.badge.exclamationmark")
          .font(.system(size: metrics.activationTextSize, weight: .semibold))
          .foregroundStyle(Color.KinoPub.text)
          .multilineTextAlignment(.center)
          .accessibilityIdentifier("auth.sessionExpired")
      }
      Text("Auth_CodeActivationTitle")
        .font(.system(size: metrics.activationTitleSize, weight: metrics.showsArtHeaders ? .heavy : .semibold))
        .multilineTextAlignment(.center)
        .foregroundStyle(Color.KinoPub.text)
      // A TV cannot open the site itself: the text says where to go and that the screen updates on its own.
      Text(metrics.activationOpensLink ? "Auth_CodeActivationText" : "Auth_CodeActivationText_TV")
        .lineLimit(nil)
        .font(.system(size: metrics.activationTextSize, weight: Font.Weight.regular))
        .foregroundStyle(metrics.showsArtHeaders ? Color.white.opacity(0.75) : Color.KinoPub.text)
        .multilineTextAlignment(.center)
        .frame(maxWidth: metrics.showsArtHeaders ? 440 : nil)
        .padding(.top, metrics.showsArtHeaders ? 0 : 16)
    }
    .background { if !metrics.showsArtHeaders { Color.KinoPub.background } }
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
            .foregroundStyle(Color.KinoPub.subtitle)
        }
      }
    } else {
      deviceCodeView
    }
  }
  
  var deviceCodeView: some View {
    VStack(spacing: 5) {
      if metrics.activationCopiesCode {
        // The site does not take the code from the link: a tap on the code (or «Скопировать») copies it to paste there.
        Button(action: copyCode) { codeText }
          .buttonStyle(.plain)
          .disabled(!canCopy)
          .accessibilityLabel(String(localized: "Auth_DeviceCode") + ", " + model.deviceCode.map(String.init).joined(separator: " "))
          .accessibilityHint(Text("Auth_CopyCode"))
          .accessibilityIdentifier("auth.code")
        copyButton
      } else {
        codeText
          .accessibilityIdentifier("auth.code")
        Text("Auth_DeviceCode")
          .foregroundStyle(Color.KinoPub.text)
          .font(.system(size: metrics.activationTextSize, weight: Font.Weight.regular))
      }
      if !metrics.activationOpensLink, !model.displayURL.isEmpty {
        Text(verbatim: model.displayURL)
          .font(.system(size: metrics.activationTextSize, weight: .semibold))
          .foregroundStyle(Color.KinoPub.text)
          .padding(.top, 12)
          .accessibilityIdentifier("auth.url")
      }
    }
    .fixedSize(horizontal: false, vertical: true)
  }

  private var codeText: some View {
    Text(model.deviceCode)
      .font(.system(size: metrics.activationCodeSize, weight: Font.Weight.bold,
                    design: metrics.activationCodeMonospaced ? .monospaced : .default))
      .foregroundStyle(Color.KinoPub.text)
      .frame(minHeight: metrics.activationCodeHeight, idealHeight: metrics.activationCodeHeight,
             maxHeight: metrics.activationCodeHeight)
  }

  private var canCopy: Bool { !model.deviceCode.isEmpty && model.phase != .expired }

  /// In place of the «Код устройства» caption: «Скопировать», «Скопировано ✓» for two seconds after a copy.
  private var copyButton: some View {
    Button(action: copyCode) {
      Label(codeCopied ? "Auth_CodeCopied" : "Auth_CopyCode", systemImage: codeCopied ? "checkmark" : "doc.on.doc")
        .font(.system(size: metrics.activationTextSize * 0.9, weight: .semibold))
        .contentTransition(.symbolEffect(.replace))
    }
    .buttonStyle(.glass)
    .controlSize(.small)
    .disabled(!canCopy)
    .sensoryFeedback(.success, trigger: copyCount)
    .accessibilityValue(Text(verbatim: codeCopied ? "copied" : "idle"))
    .accessibilityIdentifier("auth.copyCode")
    .onChange(of: model.deviceCode) { codeCopied = false }
  }

  private func copyCode() {
    guard canCopy else { return }
    PlatformPasteboard.copy(model.deviceCode)
    copyCount += 1
    withAnimation(.snappy) { codeCopied = true }
    AccessibilityNotification.Announcement(String(localized: "Auth_CodeCopiedAnnouncement")).post()
    let count = copyCount
    Task {
      try? await Task.sleep(for: .seconds(2))
      if count == copyCount { withAnimation(.snappy) { codeCopied = false } }
    }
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
          .foregroundStyle(Color.KinoPub.subtitle)
          .monospacedDigit()
          .accessibilityIdentifier("auth.status")
      }
    case .expired:
      Text("Auth_CodeExpired")
        .font(.system(size: metrics.activationTextSize * 0.85))
        .foregroundStyle(Color.KinoPub.text)
        .accessibilityIdentifier("auth.status")
    }
  }

  @ViewBuilder
  var buttons: some View {
    if metrics.activationOpensLink, model.phase != .expired {
      Button("Auth_Activate", action: { if let url = model.activationURL { openURL(url) } })
        .modifier(ActivationButton())
        .accessibilityIdentifier("auth.activate")
    }
    if model.phase == .expired || !metrics.activationOpensLink {
      Button("Auth_GetNewCode", action: { model.requestNewCode() })
        .modifier(ActivationButton())
        .accessibilityIdentifier("auth.newCode")
    }
  }
}

/// The wide white button of an iPhone and an iPad; the outlined one of a Mac.
private struct ActivationButton: ViewModifier {
  @Environment(\.chromeMetrics) private var metrics

  func body(content: Content) -> some View {
    if metrics.showsArtHeaders {
      content
        .font(.headline)
        .foregroundStyle(.black)
        .buttonSizing(.flexible)
        .buttonStyle(.glassProminent)
        .tint(.white)
        .controlSize(.large)
        .frame(maxWidth: 360)
    } else {
      content.outlinedActionButton()
    }
  }
}
