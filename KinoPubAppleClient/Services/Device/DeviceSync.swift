//
//  DeviceSync.swift
//  KinoPubAppleClient
//
//  This device's settings in the account (docs/specs/playback-1.3.md, B): after a sign-in or a launch with a stored
//  token it reads what the server sends to this device and what the device can play, writes both to the journal
//  («[device] …») and keeps them for Profile → «Устройство». Nothing waits for it: sign-in, Profile and the player
//  work the same when the server does not answer.
//
//  Writing (notify + the settings POST) is built but switched off by `writesEnabled` until the owner has checked the
//  journal lines of real devices (open question 1: the stream's track names, doubled audio with a mixed playlist).
//

import Foundation
import Observation
import KinoPubBackend
import KinoPubLogging
import OSLog

/// What Profile shows: the model, the server's switches and whether the device can do more.
struct DeviceSummary: Equatable {
  let model: String
  let server: DeviceFlags
  let capabilities: DeviceCapabilities

  /// The device can play something the server does not send it.
  var canDoMore: Bool {
    (capabilities.hevc && !server.hevc) || (capabilities.hdr && !server.hdr) || (capabilities.uhd && !server.uhd)
  }
}

@MainActor
@Observable
final class DeviceSync {
  static let shared = DeviceSync()

  /// B4 of the spec: off until the owner has checked the diagnostics on real devices. Gates `notify` and the POST.
  nonisolated static let writesEnabled = false

  enum State: Equatable {
    case idle, loading
    case loaded(DeviceSummary)
    /// The server did not answer (or does not know this device).
    case unavailable
  }

  private(set) var state: State = .idle
  @ObservationIgnored private var task: Task<Void, Never>?
  @ObservationIgnored private let defaults: UserDefaults

  static let lastWrittenKey = "device.settings.lastWritten"
  static let lastWriteRunKey = "device.settings.lastRun"
  static let fingerprintKey = "device.settings.fingerprint"
  static let notifiedKey = "device.notify.software"
  /// Writes at most once a day, or when the app, the system or the capabilities changed.
  static let writeInterval: TimeInterval = 24 * 3600

  init(defaults: UserDefaults = .standard) {
    self.defaults = defaults
  }

  /// After `.authorized`: once per launch (Profile asks again if that try failed). `afterSignIn`: the person just
  /// signed in, so the account may hear what this device is.
  func run(service: DeviceService?, afterSignIn: Bool = false) {
    guard let service else { return }
    guard task == nil else { return }
    if case .loaded = state, !afterSignIn { return }
    state = .loading
    task = Task { [weak self] in
      await self?.sync(service, afterSignIn: afterSignIn)
      self?.task = nil
    }
  }

  /// Profile appeared: a failed or skipped read is tried again.
  func refreshIfNeeded(service: DeviceService?) {
    switch state {
    case .idle, .unavailable: run(service: service)
    case .loading, .loaded: break
    }
  }

  func reset() {
    task?.cancel()
    task = nil
    state = .idle
  }

  // MARK: - The run

  private func sync(_ service: DeviceService, afterSignIn: Bool) async {
    let facts = DeviceCapabilityProbe.facts()
    let capabilities = DeviceCapabilities(facts)
    let title = DeviceCapabilityProbe.title
    let software = DeviceCapabilityProbe.software
    do {
      let device = try await service.currentDevice(title: title, hardware: facts.machine)
      let settings: DeviceSettings
      do {
        settings = try await service.settings(deviceId: device.id)
      } catch {
        guard let embedded = device.settings else { throw error }
        settings = embedded
      }
      guard !Task.isCancelled else { return }
      guard let flags = settings.flags else {
        Self.log("id \(device.id) settings without 4K / HEVC / HDR: \(settings.entries.keys.sorted().joined(separator: ","))")
        state = .unavailable
        return
      }
      state = .loaded(DeviceSummary(model: device.hardware.isEmpty ? facts.machine : device.hardware, server: flags,
                                    capabilities: capabilities))
      let last = lastWritten
      let form = DeviceSettingsPlan.form(capabilities: capabilities, server: settings, last: last)
      Self.log(Self.describe(device: device, settings: settings, facts: facts, capabilities: capabilities,
                                          form: form, hasLast: last != nil))
      guard Self.writesEnabled else { return }
      await write(form, device: device, service: service, capabilities: capabilities, title: title,
                  machine: facts.machine, software: software, afterSignIn: afterSignIn)
    } catch APIClientError.serverBusy {
      Self.log("skipped: the server is busy")
      state = .unavailable
    } catch {
      guard !Task.isCancelled else { return }
      Self.log("unavailable: \(Self.describe(error))")
      state = .unavailable
    }
  }

  /// B4: notify after a sign-in or a new app / system, then the planned settings, confirmed by a second read.
  private func write(_ form: DeviceSettingsForm?, device: Device, service: DeviceService, capabilities: DeviceCapabilities,
                     title: String, machine: String, software: String, afterSignIn: Bool) async {
    let fingerprint = "\(software) · \(capabilities.hevc)\(capabilities.hdr)\(capabilities.uhd)"
    let lastRun = defaults.object(forKey: Self.lastWriteRunKey) as? Date
    let due = afterSignIn || defaults.string(forKey: Self.fingerprintKey) != fingerprint
      || lastRun.map { Date.now.timeIntervalSince($0) > Self.writeInterval } ?? true
    guard due else { return }
    defaults.set(Date.now, forKey: Self.lastWriteRunKey)
    defaults.set(fingerprint, forKey: Self.fingerprintKey)
    if afterSignIn || defaults.string(forKey: Self.notifiedKey) != software {
      do {
        try await service.notify(title: title, hardware: machine, software: software)
        defaults.set(software, forKey: Self.notifiedKey)
        Self.log("notify sent")
      } catch {
        Self.log("notify failed: \(Self.describe(error))")
      }
    }
    guard let form else { return }
    do {
      try await service.saveSettings(deviceId: device.id, form: form)
      let confirmed = try await service.settings(deviceId: device.id)
      guard let flags = confirmed.flags else { return }
      // What the server took, not what was sent: a switch it ignored is not taken for the person's change next time.
      lastWritten = DeviceSettingsRecord(flags: flags, capabilities: capabilities)
      let ignored = DeviceSettingsPlan.ignored(sent: form, confirmed: flags)
      Self.log("written, confirmed \(Self.describe(flags))" + (ignored.isEmpty ? "" : ", ignored \(ignored.joined(separator: ","))"))
      state = .loaded(DeviceSummary(model: device.hardware.isEmpty ? machine : device.hardware, server: flags,
                                    capabilities: capabilities))
    } catch {
      Self.log("write failed: \(Self.describe(error))")
    }
  }

  private var lastWritten: DeviceSettingsRecord? {
    get { defaults.data(forKey: Self.lastWrittenKey).flatMap { try? JSONDecoder().decode(DeviceSettingsRecord.self, from: $0) } }
    set { defaults.set(newValue.flatMap { try? JSONEncoder().encode($0) }, forKey: Self.lastWrittenKey) }
  }

  // MARK: - Journal

  /// The journal («Отправить логи») and the system log: an Apple TV has no log export, its lines are read in
  /// Console.app (subsystem com.iudovenko.kinopub, text «[device]»; notice level, shown without «Include Info Messages»). Nothing here carries a token or a URL.
  nonisolated static func log(_ message: String) {
    Journal.log("device", message)
    Logger.app.notice("[device] \(Redactor.redact(message), privacy: .public)")
  }

  /// «id 77 AppleTV14,1 · server hevc=1 hdr=0 4k=0 ssl=1 mixed=0 streaming=4 (hls4) location=2 · device hevc=1
  /// hdr=1 4k=1 (machine AppleTV14,1, hdr screen 1) · plan hevc=1 hdr=1 4k=1 (writes off)».
  static func describe(device: Device, settings: DeviceSettings, facts: DeviceFacts, capabilities: DeviceCapabilities,
                       form: DeviceSettingsForm?, hasLast: Bool) -> String {
    func bit(_ value: Bool?) -> String { value.map { $0 ? "1" : "0" } ?? "-" }
    let streaming = settings.selected(DeviceSettings.streamingType)
    let location = settings.selected(DeviceSettings.serverLocation)
    let server = "server hevc=\(bit(settings.flag(DeviceSettings.supportHevc))) hdr=\(bit(settings.flag(DeviceSettings.supportHdr)))"
      + " 4k=\(bit(settings.flag(DeviceSettings.support4k))) ssl=\(bit(settings.flag(DeviceSettings.supportSsl)))"
      + " mixed=\(bit(settings.flag(DeviceSettings.mixedPlaylist)))"
      + " streaming=\(streaming.map { "\($0.id) (\($0.label))" } ?? "-") location=\(location.map { "\($0.id)" } ?? "-")"
    let can = "device hevc=\(bit(capabilities.hevc)) hdr=\(bit(capabilities.hdr)) 4k=\(bit(capabilities.uhd))"
      + " (\(facts.platform.rawValue) \(facts.machine), hevc decode \(bit(facts.decodesHEVC)), hdr screen \(bit(facts.showsHDR))"
      + (facts.screenPixels.map { ", screen \($0) px" } ?? "") + ")"
    let plan = form.map { "plan \(describe($0.flags))" } ?? "plan none\(hasLast ? " (as last written)" : "")"
    return "id \(device.id) \(device.hardware) · \(server) · \(can) · \(plan)\(writesEnabled ? "" : " (writes off)")"
  }

  static func describe(_ flags: DeviceFlags) -> String {
    "hevc=\(flags.hevc ? 1 : 0) hdr=\(flags.hdr ? 1 : 0) 4k=\(flags.uhd ? 1 : 0)"
  }

  /// The kind of failure and its status, never a URL (it could carry the token).
  static func describe(_ error: Error) -> String {
    if let api = error as? APIClientError, let status = api.httpStatus { return "HTTP \(status)" }
    if case APIClientError.networkError(let inner) = error, let url = inner as? URLError { return "URLError \(url.code.rawValue)" }
    if let url = error as? URLError { return "URLError \(url.code.rawValue)" }
    if let device = error as? DeviceServiceError { return "\(device)" }
    return Redactor.redact(String(describing: type(of: error)))
  }
}
