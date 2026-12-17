# Law5 Audio Sync Prototype — Changelog

**Version:** 0.1.1  **Build:** 2 uploaded, 3 pending (TestFlight shows 0.1.1 (1); App Store Connect restarts build numbers for each new version)
**Local project folder:** ~/Library/Bitrig/Users/3779/Projects/462ec646-d99e-4b33-a2ce-4fb4181520db
**GitHub repo:** none yet (no remote configured)
**Bundle ID:** app.bitrig.edstockly.newproject (watch: .watchkitapp)

## 0.1.1 (build 1) — 2026-12-16
- New default Send scenario "Full data set (max)": every settings field changed and full match state, for a maximum-size payload.
- Default symbol length cut from 50 ms to 30 ms (about 6–7 s per copy) for close-range use. Saved Settings from before keep their old values until reset.

## 0.1.0 (build 3) — 2026-12-16
- TestFlight delivery fix: converted from a watch-only app to a companion setup. Added a minimal iPhone app (`iPhoneApp/`, one explanatory screen) that embeds the watch app; watch Info.plist now uses `WKCompanionAppBundleIdentifier` instead of `WKWatchOnly`.

## 0.1.0 (build 2) — 2026-12-16
- Fix TestFlight processing error: background audio mode now declared as `UIBackgroundModes` = `audio` (`WKBackgroundModes` rejects it).

## 0.1.0 (build 1) — 2026-12-16
- Initial watchOS-only prototype: MFSK audio modem (Hamming(8,4) FEC, CRC-16, preamble + sync, Accelerate FFT decoder).
- Modem files are UI-free and portable: `App/Modem/Law5Packet.swift`, `Law5ModemCommon.swift`, `Law5Encoder.swift`, `Law5Decoder.swift`.
- Screens: Home, Send, Listen, Accept, Match Timer (tenths), Log, Settings.
- Clock sync: sender stamps its clock at each copy's preamble start; receiver computes offset (toggle in Settings).
- Mac loopback test of the modem (clean + noisy, 2/3/4 bits per symbol): 50/50 decodes, clock offset accurate to ~3 ms.
- Not yet tested on real watches. Payload format fields are placeholders until the Law 5 Ref Watch GameConfiguration files are attached.
