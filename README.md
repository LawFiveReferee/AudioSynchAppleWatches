# AudioSynch Apple Watches

An experiment in sending a soccer match setup and live match state from one Apple Watch to another **using sound**: the sending watch plays a short burst of tones from its speaker, and the receiving watch decodes it from its microphone. No Bluetooth, Wi-Fi or cell connection is involved. The goal is to find out whether this is reliable enough to add to a referee timer app (for example, two referees, or one referee with two watches, syncing a match clock while standing close together).

It is a watchOS app with a minimal iPhone companion app, distributed through TestFlight for testing on real watches. It is not an App Store product.

> **Status:** experimental. The first watch-to-watch tests worked. Later features (R2-style sound, confirmation handshake, timer screens) have had limited real-world testing. Expect rough edges.

## How it works

- **Modem.** Multi-frequency shift keying (MFSK): 4 to 16 tones starting at 1200 Hz, 2 to 4 bits per symbol, 30 ms symbols by default. Every message starts with a known preamble used for detection and timing.
- **Error handling.** Hamming(8,4) forward error correction with interleaving, plus a CRC-16 on the frame. A full message is about 43 bytes and is sent twice by default.
- **Payload.** A format ID, a list of only the settings that differ from that format's defaults, an optional match state (period, period start, stoppage), a message counter and a protocol version.
- **Clock sync.** The sender stamps its clock into each copy at the start of its preamble. The receiver measures when that preamble arrived and computes a clock offset, which can be switched on or off in Settings. The timer is anchored to wall-clock times rather than counting, so elapsed time is always `now − period start`.
- **Confirmation.** After the last copy, the receiving watch plays back the message counter and CRC. The sending watch listens right after its own burst and shows "Confirmed by receiver" when they match.
- **Sound.** An optional R2-D2-style sound (glides, vibrato, a flourish after each copy). The Send screen also has a do-re-mi scale button to check that Silent Mode is off, because watchOS cannot report it.

## Screens

Home, Send, Listen, Accept, Timer, Log and Settings. The Timer shows the match clock and a summary of every setting sent or received. The Log records each attempt with quality, signal-to-noise, checksum result and clock offset.

## Project layout

| Path | Contents |
| --- | --- |
| `App/Modem/` | The modem: packet format, encoder, FFT decoder. UI-free and portable, so it can be moved into another app. |
| `App/Audio/` | Audio session handling, transmitter, receiver, scale tone |
| `App/Model/` | Settings, match timer, attempt log, send scenarios |
| `App/Views/` | SwiftUI screens |
| `iPhoneApp/` | The minimal iPhone companion app that carries the watch app |
| `Samples/` | An audio sample of the R2-style sound |
| `changelog.md` | Version history |
| `AudioSynchAppleWatches-*-manifest.md` | UI manifest of every screen |

## Building

You need Xcode with the watchOS 26 SDK and a physical Apple Watch for real tests (the simulator has no microphone input).

1. Open `New Project.xcodeproj`.
2. Change the bundle identifiers of the iPhone and watch targets to your own, and set your development team. The identifiers in this repository belong to the original author's App Store Connect account.
3. Build the iPhone scheme to install both apps, and allow microphone access on the watch when asked.

The built-in format list in `App/Modem/Law5Packet.swift` holds placeholder values.

## License

MIT. See [LICENSE](LICENSE).
