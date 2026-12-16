import SwiftUI

/// Tunable modem parameters + calibration toggle, persisted in UserDefaults.
@Observable final class AppSettings {
  var config: Law5ModemConfig { didSet { save() } }
  var calibrationEnabled: Bool { didSet { UserDefaults.standard.set(calibrationEnabled, forKey: "calibrationEnabled") } }
  var counter: UInt8 { didSet { UserDefaults.standard.set(Int(counter), forKey: "counter") } }

  init() {
    if let d = UserDefaults.standard.data(forKey: "modemConfig"),
       let c = try? JSONDecoder().decode(Law5ModemConfig.self, from: d) { config = c } else { config = Law5ModemConfig() }
    calibrationEnabled = UserDefaults.standard.object(forKey: "calibrationEnabled") as? Bool ?? true
    counter = UInt8(UserDefaults.standard.integer(forKey: "counter") & 0xFF)
  }
  private func save() {
    if let d = try? JSONEncoder().encode(config) { UserDefaults.standard.set(d, forKey: "modemConfig") }
  }
  func nextCounter() -> UInt8 { counter = counter &+ 1; return counter }
  func resetModem() { config = Law5ModemConfig() }
}

enum Clock {
  static var nowMs: Double { Date().timeIntervalSince1970 * 1000 }
}
