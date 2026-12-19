import SwiftUI

/// Tunable modem parameters + calibration toggle, persisted in UserDefaults.
@Observable final class AppSettings {
  var config: Law5ModemConfig { didSet { save() } }
  var calibrationEnabled: Bool { didSet { UserDefaults.standard.set(calibrationEnabled, forKey: "calibrationEnabled") } }
  /// A measured clock offset larger than this is not applied (watch clocks are normally within a second of each other,
  /// so a big measured offset means the measurement is off, not the clocks).
  var maxOffsetSeconds: Double { didSet { UserDefaults.standard.set(maxOffsetSeconds, forKey: "maxOffsetSeconds") } }
  /// The sound both watches play when a handshake completes.
  enum ConfirmSound: String, CaseIterable, Identifiable {
    case r2Code = "R2 code + whistle", whistle = "Whistle only"
    var id: String { rawValue }
  }
  var confirmSound: ConfirmSound { didSet { UserDefaults.standard.set(confirmSound.rawValue, forKey: "confirmSound") } }
  /// What the sending watch does while it waits for the receiver's reply.
  var waitingMode: WaitingFeedback.Mode { didSet { UserDefaults.standard.set(waitingMode.rawValue, forKey: "waitingMode") } }
  /// Most times a message is sent while waiting for the receiver to confirm it.
  var maxAttempts: Int { didSet { UserDefaults.standard.set(maxAttempts, forKey: "maxAttempts") } }
  var counter: UInt8 { didSet { UserDefaults.standard.set(Int(counter), forKey: "counter") } }

  init() {
    if let d = UserDefaults.standard.data(forKey: "modemConfig"),
       let c = try? JSONDecoder().decode(Law5ModemConfig.self, from: d) { config = c } else { config = Law5ModemConfig() }
    confirmSound = ConfirmSound(rawValue: UserDefaults.standard.string(forKey: "confirmSound") ?? "") ?? .r2Code
    waitingMode = WaitingFeedback.Mode(rawValue: UserDefaults.standard.string(forKey: "waitingMode") ?? "") ?? .haptic
    let storedLimit = UserDefaults.standard.double(forKey: "maxOffsetSeconds")
    maxOffsetSeconds = storedLimit > 0 ? storedLimit : 2
    let storedAttempts = UserDefaults.standard.integer(forKey: "maxAttempts")
    maxAttempts = storedAttempts > 0 ? storedAttempts : 5
    calibrationEnabled = UserDefaults.standard.object(forKey: "calibrationEnabled") as? Bool ?? false
    counter = UInt8(UserDefaults.standard.integer(forKey: "counter") & 0xFF)
    // One-time move to the new default: trust the two watches' clocks (calibration off).
    if !UserDefaults.standard.bool(forKey: "calibrationOffDefault") {
      calibrationEnabled = false
      UserDefaults.standard.set(true, forKey: "calibrationOffDefault")
    }
    // One-time move to the new default of a single copy per attempt (earlier builds saved 2).
    if !UserDefaults.standard.bool(forKey: "singleCopyDefault") {
      if config.repeats == 2 { config.repeats = 1 }
      UserDefaults.standard.set(true, forKey: "singleCopyDefault")
    }
  }
  private func save() {
    if let d = try? JSONEncoder().encode(config) { UserDefaults.standard.set(d, forKey: "modemConfig") }
  }
  func confirmSamples() -> [Float] {
    switch confirmSound {
    case .r2Code: return Law5R2Sound.codeAndWhistle(volume: config.volume)
    case .whistle: return Law5Encoder.confirmFanfare(volume: config.volume)
    }
  }
  func nextCounter() -> UInt8 { counter = counter &+ 1; return counter }
  func resetModem() { config = Law5ModemConfig() }
}

enum Clock {
  static var nowMs: Double { Date().timeIntervalSince1970 * 1000 }
}
