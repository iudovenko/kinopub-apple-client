//
//  LogExport.swift
//  KinoPubAppleClient
//
//  «Отправить логи» (Profile › Приложение and the player's settings menu): builds one .txt file — device, versions,
//  the diagnostic journal of the last days and this run's OS log — and hands it to the share sheet. Nothing is sent
//  anywhere by itself.
//

import SwiftUI
import KinoPubLogging
#if os(iOS)
import UIKit
#endif

@MainActor
@Observable
final class LogExportState {
  struct File: Identifiable { let url: URL; var id: URL { url } }

  private(set) var isPreparing = false
  var file: File?
  var errorText: String?

  func prepare() {
    guard !isPreparing else { return }
    isPreparing = true
    Journal.log("app", "logs exported")
    let header = LogExport.header()
    let name = LogExport.fileName()
    Task.detached(priority: .userInitiated) {
      do {
        let url = try Journal.export(header: header, fileName: name)
        await MainActor.run { self.file = File(url: url); self.isPreparing = false }
      } catch {
        await MainActor.run { self.errorText = error.localizedDescription; self.isPreparing = false }
      }
    }
  }
}

enum LogExport {
  /// «KinoPub-logs-2026-12-16-2141.txt», local time.
  static func fileName(now: Date = Date()) -> String {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.dateFormat = "yyyy-MM-dd-HHmm"
    return "KinoWatch-logs-\(formatter.string(from: now)).txt"
  }

  static func header() -> String {
    let info = Bundle.main.infoDictionary
    let version = info?["CFBundleShortVersionString"] as? String ?? "?"
    let build = info?["CFBundleVersion"] as? String ?? "?"
    var lines = ["KinoWatch \(version) (\(build))", "Exported: \(Date().formatted(.iso8601))"]
    #if os(iOS)
    var system = utsname()
    uname(&system)
    let model = withUnsafeBytes(of: &system.machine) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
    lines.append("Device: \(model), \(UIDevice.current.systemName) \(UIDevice.current.systemVersion)")
    #endif
    lines.append("Locale: \(Locale.current.identifier), time zone: \(TimeZone.current.identifier)")
    return lines.joined(separator: "\n")
  }

  /// «3 дня · 1,4 МБ», «Пусто» when the journal has nothing.
  static func summary() -> String {
    #if DEBUG
    // Snapshot tests (`-fixtureFixedDates YES`): the journal grows with every run, its size must not show.
    if UserDefaults.standard.bool(forKey: "fixtureFixedDates") {
      return String(localized: "Profile_Row_LogsInfo \(3) \(ByteCountFormatter.string(fromByteCount: 512_000, countStyle: .file))")
    }
    #endif
    let size = Journal.size()
    guard size > 0 else { return String(localized: "Profile_Row_LogsEmpty") }
    let bytes = ByteCountFormatter.string(fromByteCount: Int64(size), countStyle: .file)
    let days = Journal.oldestDate().map { max(Calendar.current.dateComponents([.day], from: $0, to: Date()).day ?? 0, 0) + 1 } ?? 1
    return String(localized: "Profile_Row_LogsInfo \(days) \(bytes)")
  }

  /// Lifecycle lines for the journal: launch, background / foreground (what a locked iPad does to playback).
  static func startAppJournal() {
    let info = Bundle.main.infoDictionary
    Journal.log("app", "launch \(info?["CFBundleShortVersionString"] as? String ?? "?") (\(info?["CFBundleVersion"] as? String ?? "?"))")
    #if os(iOS)
    let center = NotificationCenter.default
    let events: [(Notification.Name, String)] = [
      (UIApplication.didEnterBackgroundNotification, "background"),
      (UIApplication.willEnterForegroundNotification, "foreground"),
      (UIApplication.protectedDataWillBecomeUnavailableNotification, "device locked"),
      (UIApplication.protectedDataDidBecomeAvailableNotification, "device unlocked"),
      (UIApplication.didReceiveMemoryWarningNotification, "memory warning"),
      (UIApplication.willTerminateNotification, "terminate")
    ]
    for (name, text) in events {
      center.addObserver(forName: name, object: nil, queue: nil) { _ in Journal.log("app", text) }
    }
    #endif
  }
}

#if os(iOS)
/// The system share sheet for a prepared file.
struct ActivityView: UIViewControllerRepresentable {
  let url: URL
  func makeUIViewController(context: Context) -> UIActivityViewController {
    UIActivityViewController(activityItems: [url], applicationActivities: nil)
  }
  func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
#endif

extension View {
  /// The share sheet once the file is ready (a popover at this view on an iPad, a sheet on a phone) and the alert
  /// if it could not be built.
  func logExportPresentation(_ state: LogExportState) -> some View {
    modifier(LogExportPresentation(state: state))
  }
}

private struct LogExportPresentation: ViewModifier {
  @Bindable var state: LogExportState

  func body(content: Content) -> some View {
    content
    #if os(iOS)
      .popover(item: $state.file) { file in
        ActivityView(url: file.url)
          .frame(minWidth: 320, minHeight: 420)
      }
    #endif
      .alert("Logs_ExportFailed", isPresented: Binding(get: { state.errorText != nil },
                                                       set: { if !$0 { state.errorText = nil } })) {
        Button("OK", role: .cancel) {}
      } message: {
        Text(verbatim: state.errorText ?? "")
      }
  }
}
