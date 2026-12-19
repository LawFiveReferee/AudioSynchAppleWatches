import AVFoundation
import SwiftUI
import WatchKit

/// What the sending watch does while it waits for the receiver's reply, so the person knows the
/// process is still active: a quiet sound (a random style from `WaitingSounds.all`, never repeating
/// until all have been used), a gentle tap on the wrist, both, or nothing.
///
/// The sound is played through the SAME audio engine that listens for the reply (see `attach(to:)`):
/// a second engine running beside the microphone engine can hang the watch's audio system.
@Observable final class WaitingFeedback: @unchecked Sendable {
  enum Mode: String, CaseIterable, Identifiable {
    case off = "Off", sound = "Sound", haptic = "Haptic", both = "Sound + haptic"
    var id: String { rawValue }
    var hasSound: Bool { self == .sound || self == .both }
    var hasHaptic: Bool { self == .haptic || self == .both }
  }

  /// HAPTIC STYLE: change these two lines to use another tap or pace.
  static let hapticType: WKHapticType = .click
  static let hapticInterval: Double = 1.4

  /// Name of the sound style playing now (or last played), for display and the log.
  private(set) var styleName = ""
  private(set) var active = false

  @ObservationIgnored private var shuffler = WaitingSoundShuffler()
  @ObservationIgnored private var attachedEngine: AVAudioEngine?    // the listening engine (not owned)
  @ObservationIgnored private var attachedPlayer: AVAudioPlayerNode?
  @ObservationIgnored private var ownEngine: AVAudioEngine?         // only for the Settings preview
  @ObservationIgnored private var ownPlayer: AVAudioPlayerNode?
  @ObservationIgnored private var standalone = false
  @ObservationIgnored private var renderTask: Task<Void, Never>?
  @ObservationIgnored private var hapticTask: Task<Void, Never>?
  @ObservationIgnored private var endTask: Task<Void, Never>?
  @ObservationIgnored private var generation = 0

  /// Adds a player to the engine that is about to start listening. Call before `engine.start()`.
  func attach(to engine: AVAudioEngine) {
    detach()
    guard let fmt = AVAudioFormat(standardFormatWithSampleRate: WaitingSounds.sampleRate, channels: 1) else { return }
    let node = AVAudioPlayerNode()
    engine.attach(node)
    engine.connect(node, to: engine.mainMixerNode, format: fmt)
    attachedEngine = engine; attachedPlayer = node
  }

  /// Forget the engine (call after it has stopped).
  func detach() { attachedPlayer = nil; attachedEngine = nil }

  /// Starts the feedback for a wait of about `seconds`. The sound stays under the lowest modem tone.
  /// `standalone` (the Settings preview) lets the sound use its own engine; otherwise it plays only
  /// through an engine given to `attach(to:)`.
  @MainActor
  func begin(mode: Mode, config: Law5ModemConfig, seconds: Double, log: AttemptLog? = nil, standalone: Bool = false) {
    stop()
    guard mode != .off else { return }
    self.standalone = standalone
    active = true
    generation += 1
    let gen = generation
    if mode.hasSound {
      let styles = WaitingSounds.all
      let style = styles[shuffler.next(count: styles.count)]
      styleName = style.name
      log?.add(LogEntry(kind: "Waiting sound", bytes: 0, note: style.name))
      let ceiling = max(300, config.baseFrequency - 150)
      renderTask = Task.detached(priority: .utility) { [weak self] in
        let samples = WaitingSounds.render(style, seconds: seconds, ceilingHz: ceiling)
        guard !Task.isCancelled else { return }
        await self?.play(samples, generation: gen)
      }
    }
    // Never outlast the wait it was started for.
    endTask = Task { @MainActor [weak self] in
      try? await Task.sleep(for: .seconds(seconds + 0.2))
      if !Task.isCancelled, self?.generation == gen { self?.stop() }
    }
    if mode.hasHaptic {
      hapticTask = Task { @MainActor in
        while !Task.isCancelled {
          WKInterfaceDevice.current().play(Self.hapticType)
          try? await Task.sleep(for: .seconds(Self.hapticInterval))
        }
      }
    }
  }

  @MainActor
  private func play(_ samples: [Float], generation gen: Int) async {
    guard gen == generation, !samples.isEmpty,
          let fmt = AVAudioFormat(standardFormatWithSampleRate: WaitingSounds.sampleRate, channels: 1),
          let buf = AVAudioPCMBuffer(pcmFormat: fmt, frameCapacity: AVAudioFrameCount(samples.count)) else { return }
    buf.frameLength = AVAudioFrameCount(samples.count)
    samples.withUnsafeBufferPointer { buf.floatChannelData![0].update(from: $0.baseAddress!, count: $0.count) }

    if let eng = attachedEngine, let node = attachedPlayer {            // normal case: share the listening engine
      guard eng.isRunning else { return }
      node.scheduleBuffer(buf, completionHandler: nil)
      node.play()
      return
    }
    guard standalone else { return }                                    // never start a second engine beside the microphone
    try? await AudioHealth.activateSession()
    guard gen == generation else { return }
    let eng = AVAudioEngine(), node = AVAudioPlayerNode()
    eng.attach(node); eng.connect(node, to: eng.mainMixerNode, format: fmt)
    do { try eng.start() } catch { return }
    ownEngine = eng; ownPlayer = node
    node.scheduleBuffer(buf, completionHandler: nil)
    node.play()
  }

  /// Stops at once.
  func stop() {
    generation += 1
    renderTask?.cancel(); renderTask = nil
    hapticTask?.cancel(); hapticTask = nil
    endTask?.cancel(); endTask = nil
    active = false
    if let node = attachedPlayer, node.engine?.isRunning == true { node.stop() }
    if let eng = ownEngine { ownPlayer?.stop(); eng.stop(); ownEngine = nil; ownPlayer = nil }
  }
}
