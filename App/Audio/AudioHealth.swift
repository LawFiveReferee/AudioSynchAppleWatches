import AVFoundation
import SwiftUI

/// Route / volume warnings. watchOS exposes no silent-mode flag, so that one is a static reminder.
@Observable final class AudioHealth {
  var volume: Float = 1
  var routeName = ""
  var speakerRouted = true
  var micGranted = false
  var micDenied = false
  var outputLatencyMs: Double = 0

  var warnings: [String] {
    var w: [String] = []
    if volume < 0.5 { w.append("Volume is low (\(Int(volume * 100))%). Raise it.") }
    if !speakerRouted { w.append("Audio is routed to \(routeName), not the speaker.") }
    if micDenied { w.append("Microphone access denied. Enable it in Settings.") }
    return w
  }

  func refresh() {
    let s = AVAudioSession.sharedInstance()
    volume = s.outputVolume
    let outs = s.currentRoute.outputs
    routeName = outs.first?.portName ?? "none"
    speakerRouted = outs.isEmpty || outs.allSatisfy { $0.portType == .builtInSpeaker }
    outputLatencyMs = s.outputLatency * 1000
    switch AVAudioApplication.shared.recordPermission {
    case .granted: micGranted = true; micDenied = false
    case .denied: micGranted = false; micDenied = true
    default: micGranted = false; micDenied = false
    }
  }

  func requestMic() async -> Bool {
    let ok = await AVAudioApplication.requestRecordPermission()
    refresh(); return ok
  }

  static func activateSession() async throws {
    let s = AVAudioSession.sharedInstance()
    do { try s.setCategory(.playAndRecord, mode: .measurement, options: []) }
    catch { try s.setCategory(.playAndRecord, mode: .default, options: []) }
    try await s.activate()
  }
}
