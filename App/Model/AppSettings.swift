import SwiftUI

/// Tunable modem parameters + calibration toggle, persisted in UserDefaults.
@Observable final class AppSettings {
  var config: Law5ModemConfig { didSet { save() } }
  var calibrationEnabled: Bool { didSet { UserDefaults.standard.set(calibrationEnabled, forKey: "calibrationEnabled") } }
  /// The sound both watches play when a handshake completes.
  enum ConfirmSound: String, CaseIterable, Identifiable {
    case r2Code = "R2 code + whistle", whistle = "Whistle only"
    var id: String { rawValue }
  }
  var confirmSound: ConfirmSound { didSet { UserDefaults.standard.set(confirmSound.rawValue, forKey: "confirmSound") } }
  var counter: UInt8 { didSet { UserDefaults.standard.set(Int(counter), forKey: "counter") } }

  init() {
    if let d = UserDefaults.standard.data(forKey: "modemConfig"),
       let c = try? JSONDecoder().decode(Law5ModemConfig.self, from: d) { config = c } else { config = Law5ModemConfig() }
    confirmSound = ConfirmSound(rawValue: UserDefaults.standard.string(forKey: "confirmSound") ?? "") ?? .r2Code
    calibrationEnabled = UserDefaults.standard.object(forKey: "calibrationEnabled") as? Bool ?? true
    counter = UInt8(UserDefaults.standard.integer(forKey: "counter") & 0xFF)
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
