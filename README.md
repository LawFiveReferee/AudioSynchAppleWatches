# AudioSync Apple Watches

An experiment in sending a soccer match setup and live match state from one Apple Watch to another **using sound**: the sending watch plays a short burst of tones from its speaker, and the receiving watch decodes it from its microphone. No Bluetooth, Wi-Fi or cell connection is involved. The goal is to find out whether this is reliable enough to add to a referee timer app (for example, two referees, or one referee with two watches, syncing a match clock while standing close together).

It is a watchOS app with a minimal iPhone companion app, distributed through TestFlight for testing on real watches. It is not an App Store product.

> **Status:** experimental. The first watch-to-watch tests worked. Later features (R2-style sound, confirmation handshake, timer screens) have had limited real-world testing. Expect rough edges.

## Hear it

[`Samples/Simulated-session-stereo.m4a`](Samples/Simulated-session-stereo.m4a) (also as `.wav`) is a simulated session made with the project's own encoder: the left channel is the sending watch, the right channel is the receiving watch. Use headphones. You hear a first attempt that gets no answer (with the sender's purring waiting sound), a second attempt, the receiver's confirmation, the sender's closing signal and the R2-style chirps and whistle on both watches. [`Samples/Simulated-session-stereo.md`](Samples/Simulated-session-stereo.md) has the timeline and the decode check.

## Use it in your own watch app

The modem is plain Swift with no UI and no third-party code, in `Shared/Modem/`. You can copy that folder into your own watchOS (or iOS) project. `Law5Encoder` turns bytes into audio samples, `Law5Decoder` turns microphone samples back into bytes, and `Law5Packet` / `Law5TablePacket` are example message formats. `App/Audio/Transmitter.swift` and `App/Audio/Receiver.swift` show how to play and record them, and how the confirmation handshake works. Your own message format only needs to turn into a byte array of at most 200 bytes.

## How it works

- **Modem.** Multi-frequency shift keying (MFSK): 4 to 16 tones starting at 1200 Hz, 2 to 4 bits per symbol, 30 ms symbols by default. Every message starts with a known preamble used for detection and timing.
- **Error handling.** Hamming(8,4) forward error correction with interleaving, plus a CRC-16 on the frame. A full message is about 43 bytes and is sent once by default; the sender resends it if the receiver does not confirm.
- **Payload.** A format ID, a list of only the settings that differ from that format's defaults, an optional match state (period, period start, stoppage), a message counter and a protocol version.
- **Clock sync.** The sender stamps its clock (st) into each copy at the start of its sound and sends each timer as its elapsed time at that moment (et), not as a start time. The receiver computes elapsed = et + (now − base). By default base is st (it trusts that both watches' clocks agree). With "Calibrate clock offset" on, base is the receiver's own clock reading when the sound arrived, which cancels any difference between the clocks but adds the microphone's own delay. Nothing depends on how long the transfer takes. Both watches show st, et, the arrival time and the formula's result on the Timer screen.
- **Confirmation.** After the last copy, the receiving watch plays back the message counter and CRC. The sending watch listens right after its own burst and shows "Confirmed by receiver" when they match. A message is sent once; if the receiver reports a checksum error, or no confirmation arrives, the watch sends it again, up to 5 attempts. The sender then sends a short closing signal so the receiver knows its confirmation was heard (a three-way handshake), and both watches play the confirmation whistle.
- **Sound.** An optional R2-D2-style sound (glides, vibrato, a flourish after each copy, low whistles in the long pauses and clicks in the short ones). A confirmed handshake ends with a burst of rapid R2-style chirps and a long whistle on both watches (or a shorter whistle, selectable in Settings). The Send screen also has a do-re-mi scale button to check that Silent Mode is off, because watchOS cannot report it.

## Data tables

By default the watches send the Law 5 referee settings and match state in a compact encoding. In the iPhone app you can also create your own tables: each row has a label (column 1) and a value (column 2), and a row can be text, a count-up timer or a count-down timer. The tables sync to the paired watch, where you choose one on the Send screen. The receiving watch shows your labels and values. The first timer row is shown as the main clock and the second as a secondary clock; with no timer the watch shows the time of day and the date. Tables are limited to 200 bytes, and sending takes about 0.12 seconds per byte per copy.

## Screens

Home, Send, Listen, Timer, Log and Settings. When a message arrives intact, the listening watch goes straight to the Timer with the received data. The Timer shows the match clock and a summary of every setting sent or received. The Log records each attempt with quality, signal-to-noise, checksum result and clock offset.

## Waiting feedback (adding your own style)

While the sending watch waits for the receiver's reply it can play a quiet low sound, tap the wrist, do both, or do nothing (Settings > Modem > While waiting). Several sound styles take turns in random order, and none repeats until all have been used once.

To add your own sound style, open `Shared/Modem/Law5WaitingSounds.swift` (Foundation only, so it works in any app):

1. Write a struct that conforms to `WaitingSoundStyle`: an `id`, a `name`, and `render(seconds:sampleRate:ceilingHz:seed:)`, which returns mono `Float` samples. Loudness is matched for you. Keep every frequency, harmonics included, at or below `ceilingHz` so the sound never lands on the data tones the microphone is listening for.
2. Add an instance to `WaitingSounds.all`.

The haptic tap and its pace are two constants at the top of `App/Audio/WaitingFeedback.swift`. Audio samples of candidate styles are in `Samples/WaitingSounds/`.

## Project layout

| Path | Contents |
| --- | --- |
| `Shared/Modem/` | The modem: packet formats (Law 5 and free-form tables), encoder, FFT decoder. UI-free and portable, so it can be moved into another app. |
| `Shared/` | Table model and iPhone-to-watch sync, used by both apps |
| `App/Audio/` | Audio session handling, transmitter, receiver, scale tone |
| `App/Model/` | Settings, match timer, attempt log, send scenarios |
| `App/Views/` | SwiftUI screens |
| `iPhoneApp/` | The iPhone app: a table editor, and the carrier for the watch app |
| `Samples/` | Audio samples: the R2-style sound and the waiting-sound candidates |
| `changelog.md` | Version history |
| `AudioSyncAppleWatches-*-manifest.md` | UI manifest of every screen |

## Building

You need Xcode with the watchOS 26 SDK and a physical Apple Watch for real tests (the simulator has no microphone input).

1. Open `AudioSync Apple Watches.xcodeproj`.
2. Change the bundle identifiers of the iPhone and watch targets to your own, and set your development team. The identifiers in this repository belong to the original author's App Store Connect account.
3. Build the iPhone scheme to install both apps, and allow microphone access on the watch when asked.

The built-in format list in `Shared/Modem/Law5Packet.swift` holds placeholder values.

## License

MIT. See [LICENSE](LICENSE).
