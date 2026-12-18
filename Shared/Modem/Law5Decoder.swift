// Law5Decoder.swift
// Self-contained: no UI dependencies. Streaming MFSK decoder using Accelerate FFTs.
// Feed it consecutive mono Float chunks; it finds the preamble, demodulates, applies FEC and CRC.
// Not thread-safe: call from one serial queue.

import Foundation
import Accelerate

public final class Law5Decoder {
  public enum State { case waiting, receiving }

  public struct Frame {
    public var payload: [UInt8]            // empty if CRC failed
    public var rawBytes: [UInt8]
    public var crcOK: Bool
    public var preambleStartMs: Double     // receiver clock at preamble start
    public var preambleScore: Float
    public var signalQuality: Float        // 0...1 mean energy share of the winning tone
    public var snrDb: Float
    public var hammingCorrections: Int
    public var processingSeconds: Double   // CPU/wall time spent in lock + demod
    public var airtimeSeconds: Double
  }

  public enum Event {
    case preambleDetected(startMs: Double, score: Float)
    case frame(Frame)
  }

  public struct FeedResult {
    public var events: [Event]
    public var rms: Float
    public var peak: Float
    public var state: State
    public var symbolsDone = 0             // while receiving: data symbols demodulated so far
    public var symbolsTotal = 0            // while receiving: data symbols expected (the length byte's until the length is known)
    public var frameBytes = 0              // while receiving: frame size in bytes once the length byte is decoded, else 0
  }

  public var config: Law5ModemConfig { didSet { reset() } }

  private var sr: Double = 0
  private var S = 0, W = 0, N = 0, half = 0, hop = 0
  private var log2n: vDSP_Length = 0
  private var setup: FFTSetup?
  private var window: [Float] = []
  private var frameBuf: [Float] = []
  private var re: [Float] = [], im: [Float] = [], mags: [Float] = []
  private var bins: [Int] = []

  private var buffer: [Float] = []
  private var bufferStart = 0            // absolute index of buffer[0]
  private var anchorAbs = 0
  private var anchorMs: Double = 0

  private var scanPos = 0
  private var bestScore: Float = 0
  private var bestPos = 0
  private var receiving = false
  private var dataStart = 0
  private var lockScore: Float = 0
  private var lockMs: Double = 0
  private var symbols: [Int] = []
  private var ratios: [Float] = []
  private var snrs: [Float] = []
  private var targetSymbols = 0
  private var frameBytesTotal = 0
  private var processing: Double = 0

  public init(config: Law5ModemConfig) { self.config = config }
  deinit { if let s = setup { vDSP_destroy_fftsetup(s) } }

  public func reset() {
    buffer.removeAll(keepingCapacity: true); bufferStart = 0; scanPos = 0
    bestScore = 0; receiving = false; sr = 0
    symbols = []; ratios = []; snrs = []
  }

  private func configure(sampleRate: Double) {
    sr = sampleRate
    S = Int((config.symbolMs / 1000 * sr).rounded())
    W = Int(Double(S) * 0.6)
    var n = 256; var l: vDSP_Length = 8
    while n < W { n <<= 1; l += 1 }
    N = n; half = n / 2; log2n = l; hop = max(1, S / 4)
    if let s = setup { vDSP_destroy_fftsetup(s) }
    setup = vDSP_create_fftsetup(l, FFTRadix(kFFTRadix2))
    window = [Float](repeating: 0, count: W)
    vDSP_hann_window(&window, vDSP_Length(W), Int32(vDSP_HANN_NORM))
    frameBuf = [Float](repeating: 0, count: N)
    re = [Float](repeating: 0, count: half); im = re; mags = re
    bins = (0..<config.toneCount).map { min(half - 2, max(1, Int((config.frequency(ofTone: $0) * Double(N) / sr).rounded()))) }
    scanPos = bufferStart + buffer.count
    bestScore = 0; receiving = false
  }

  /// Per-tone energy for the analysis window of the symbol starting at absolute sample `abs`.
  private func toneEnergies(at abs: Int) -> [Float] {
    let start = abs + (S - W) / 2 - bufferStart
    for i in 0..<W { frameBuf[i] = buffer[start + i] * window[i] }
    re.withUnsafeMutableBufferPointer { rp in
      im.withUnsafeMutableBufferPointer { ip in
        var split = DSPSplitComplex(realp: rp.baseAddress!, imagp: ip.baseAddress!)
        frameBuf.withUnsafeBytes { raw in
          vDSP_ctoz(raw.bindMemory(to: DSPComplex.self).baseAddress!, 2, &split, 1, vDSP_Length(half))
        }
        vDSP_fft_zrip(setup!, &split, 1, log2n, FFTDirection(FFT_FORWARD))
        mags.withUnsafeMutableBufferPointer { mp in
          vDSP_zvmags(&split, 1, mp.baseAddress!, 1, vDSP_Length(half))
        }
      }
    }
    return bins.map { b in max(mags[b - 1], mags[b], mags[b + 1]) }
  }

  private func preambleScore(at abs: Int) -> Float {
    let tones = config.preambleTones
    var sum: Float = 0
    for (i, t) in tones.enumerated() {
      let e = toneEnergies(at: abs + i * S)
      let total = e.reduce(0, +)
      sum += total > 1e-9 ? e[t] / total : 0
      if i == 1 && sum / 2 < 0.25 { return sum / 2 }
    }
    return sum / Float(tones.count)
  }

  private func msFor(abs: Int) -> Double { anchorMs + Double(abs - anchorAbs) / sr * 1000 }

  public func feed(_ samples: [Float], sampleRate: Double, chunkStartMs: Double) -> FeedResult {
    var rms: Float = 0, peak: Float = 0
    samples.withUnsafeBufferPointer { p in
      if let base = p.baseAddress, p.count > 0 {
        vDSP_rmsqv(base, 1, &rms, vDSP_Length(p.count)); vDSP_maxmgv(base, 1, &peak, vDSP_Length(p.count))
      }
    }
    if sampleRate != sr || S == 0 { configure(sampleRate: sampleRate) }
    anchorAbs = bufferStart + buffer.count
    anchorMs = chunkStartMs
    buffer += samples

    let t0 = CFAbsoluteTimeGetCurrent()
    var events: [Event] = []
    let preLen = config.preambleTones.count * S
    let thr = config.detectThreshold
    var progressed = true
    while progressed {
      progressed = false
      let end = bufferStart + buffer.count
      if !receiving {
        let need = preLen + S
        guard scanPos + need <= end else { break }
        let s = preambleScore(at: scanPos)
        if s >= thr && s > bestScore { bestScore = s; bestPos = scanPos }
        if bestScore >= thr && scanPos - bestPos >= 3 * S {
          // refine alignment around the best coarse hit
          var bp = bestPos, bs = bestScore
          for off in stride(from: -S / 8, through: S / 8, by: max(1, S / 16)) where off != 0 {
            let p = bestPos + off
            if p >= bufferStart && p + need <= end {
              let v = preambleScore(at: p); if v > bs { bs = v; bp = p }
            }
          }
          receiving = true; dataStart = bp + preLen; lockScore = bs; lockMs = msFor(abs: bp)
          symbols = []; ratios = []; snrs = []; frameBytesTotal = 0; processing = 0
          targetSymbols = (32 + config.bitsPerSymbol - 1) / config.bitsPerSymbol
          bestScore = 0
          events.append(.preambleDetected(startMs: lockMs, score: bs))
        } else { scanPos += hop }
        progressed = true
      } else {
        // demodulate symbols as they become available
        while symbols.count < targetSymbols && dataStart + (symbols.count + 1) * S <= end {
          let e = toneEnergies(at: dataStart + symbols.count * S)
          var best = 0
          for k in 1..<e.count where e[k] > e[best] { best = k }
          let total = e.reduce(0, +)
          let rest = max(1e-12, (total - e[best]) / Float(max(1, e.count - 1)))
          symbols.append(best)
          ratios.append(total > 1e-12 ? e[best] / total : 0)
          snrs.append(10 * log10f(max(1e-12, e[best]) / rest))
        }
        if frameBytesTotal == 0 && symbols.count >= targetSymbols {
          let first = Law5Framing.decodeSymbols(symbols, bitsPerSymbol: config.bitsPerSymbol).bytes
          let len = Int(first.first ?? 255)
          if len < 1 || len > Law5Framing.maxPayload {
            events.append(.frame(finish(rawBytes: first, corrections: 0, t0: t0)))
          } else {
            frameBytesTotal = len + 3
            targetSymbols = config.symbolCount(forFrameBytes: frameBytesTotal)
          }
          progressed = true
        } else if frameBytesTotal > 0 && symbols.count >= targetSymbols {
          let (bytes, corr) = Law5Framing.decodeSymbols(symbols, bitsPerSymbol: config.bitsPerSymbol)
          events.append(.frame(finish(rawBytes: Array(bytes.prefix(frameBytesTotal)), corrections: corr, t0: t0)))
          progressed = true
        }
      }
    }
    if receiving { processing += CFAbsoluteTimeGetCurrent() - t0 }

    // trim consumed audio
    let keep = (receiving ? dataStart + symbols.count * S : (bestScore >= thr ? bestPos : scanPos)) - S
    if keep > bufferStart {
      let drop = min(keep - bufferStart, buffer.count)
      buffer.removeFirst(drop); bufferStart += drop
    }
    return FeedResult(events: events, rms: rms, peak: peak, state: receiving ? .receiving : .waiting,
                      symbolsDone: receiving ? symbols.count : 0, symbolsTotal: receiving ? targetSymbols : 0,
                      frameBytes: receiving ? frameBytesTotal : 0)
  }

  private func finish(rawBytes: [UInt8], corrections: Int, t0: Double) -> Frame {
    let payload = Law5Framing.unframe(rawBytes)
    let quality = ratios.isEmpty ? 0 : ratios.reduce(0, +) / Float(ratios.count)
    let snr = snrs.isEmpty ? 0 : snrs.reduce(0, +) / Float(snrs.count)
    processing += CFAbsoluteTimeGetCurrent() - t0
    let frame = Frame(payload: payload ?? [], rawBytes: rawBytes, crcOK: payload != nil,
                      preambleStartMs: lockMs, preambleScore: lockScore, signalQuality: quality, snrDb: snr,
                      hammingCorrections: corrections, processingSeconds: processing,
                      airtimeSeconds: Double(config.preambleTones.count + symbols.count) * config.symbolMs / 1000)
    scanPos = dataStart + symbols.count * S
    receiving = false; bestScore = 0
    symbols = []; ratios = []; snrs = []; frameBytesTotal = 0
    return frame
  }
}
