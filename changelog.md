# AudioSync Apple Watches — Changelog
(formerly "AudioSynch Apple Watches" and "Law5 Audio Sync Prototype")

**Version:** 0.6.0  **Build:** 1 (uploaded to TestFlight 2026-12-19; includes everything since 0.5.3)
**Local project folder:** ~/Library/Bitrig/Users/3779/Projects/462ec646-d99e-4b33-a2ce-4fb4181520db
**GitHub repo:** https://github.com/LawFiveReferee/AudioSynchAppleWatches (still has the old spelling; rename pending in GitHub settings)
**Bundle ID:** app.bitrig.edstockly.newproject (watch: .watchkitapp)

## 0.6.0 (build 1) — 2026-12-19
**Protocol version 3: both watches must run this version.** An older build's messages are not understood by a newer one, and the other way round.
- **The message now carries st and et.** Each copy already carried st, the sender's clock reading when that copy's sound starts. Timers are now sent as et, their elapsed time at st (4 bytes), instead of a start time in the sender's clock (6 bytes). Law 5 state: period elapsed, stoppage elapsed (only during a stoppage) and the two accumulated times. Table timers: elapsed at st plus the running flag. A copy's et is worked out from that copy's own st, so resent or repeated copies stay correct. Messages are 4 to 8 bytes shorter.
- **Receiver formula: elapsed = et + (now − base).** `base` is st (both watches' clocks assumed equal) or, when Calibrate clock offset is on and the offset is within the limit, the receiver's own clock reading when the sound arrived. Checked in a Mac test with a receiver clock ahead by +300 ms and behind by 2 s and a 40 ms microphone delay: using st gives an error equal to the clock difference (+300 ms, −2000 ms); using the arrival time gives −40 ms (the microphone delay) whatever the clock difference. Every addition and subtraction in that test came out with the sign described.
- **Calibrate clock offset is now Off by default** (a one-time reset on first launch of this version). With it Off the receiver uses st. Settings > Clock sync explains both modes. The Ignore offsets over limit still applies when it is On.
- **Sync values on both watches.** The Timer screen has a new block showing st, the arrival time and the difference (receiver), et, which base was used, now − base and et + (now − base), live. Read the same block on both watches to compare.
- Mac tests: encode/decode round trips for Law 5 (with and without a stoppage) and tables (running and paused timers), and the full three-step handshake over audio: 30 of 30, 90 of 90 copies.

## 0.5.3 (build 1) — 2026-12-18
Timers on the two watches were sometimes 5 to 10 s apart although the watch clocks agree within a second. I could not find one proven cause by reading the code, so this version does three things and adds the data needed to find the rest.
- **Offset limit.** A measured clock offset larger than a limit (Settings > Clock sync > Ignore offsets over, default 2 s) is no longer applied, because watch clocks normally agree within a second and a big measured offset means the measurement is wrong. The Log note says "offset +6.1 s ignored".
- **Send timing.** The sender stamps its clock into the message assuming sound starts a fixed lead time after building begins. If building the audio took longer than that on a slow watch, sound started late and the receiver measured an offset too large by the delay. The sender now checks the real slack, rebuilds with a longer lead until there is some, and logs "build, lead, slack" (with "LATE" if it still failed) in the Send log entry.
- **Timer screen readout.** Received data shows the measured offset and whether it was applied or ignored.
- Checked: the decoder's timing arithmetic gives the offset to within 3 ms in Mac tests at several buffer sizes and sample rates (48, 24 and 16 kHz), so the decoder is not the source. If timers are still off, share the Log (Log > Share) from both watches: the Receive entries show the raw offset and the Send entries show build, lead and slack.

## 0.5.2 (build 1) — 2026-12-18
- **iPhone app lists every watch it knows.** The paired watch is shown as Active with its status (paired, app installed), connection (reachable now or not) and the installed app version and build. Each other watch is shown as Inactive with "Not paired" and the version it last reported. "Tables last sent" is removed.
- iOS gives an app no way to read a watch's name or the app version on it, and nothing at all about a watch that is not paired. So each watch now reports itself (id, name, size, version, build) to the iPhone through WatchConnectivity whenever its app starts, and the iPhone remembers every watch that has reported (`Shared/WatchInfo.swift`, `Shared/TableSync.swift`). The active watch is the one whose report is on the session now. A watch with no custom name is called "Apple Watch 49 mm Ultra" or similar, from its screen size.
- **A watch appears only after it has run this version once.** To fill the list: install 0.5.2 on the paired watch and open the app, then switch pairing to the other watch, install and open it there. The first watch then stays listed as Inactive. Swipe an inactive watch to forget it.
- Not tested with real watches: the simulator has no paired watch.

## 0.5.1 (build 1) — 2026-12-18
- **Accept screen removed.** When the listening watch decodes an intact message it loads it into the timer and shows the Timer straight away (Back goes to the home screen). The confirmation handshake continues in the background. There is no Decline any more; "New Session" on the Timer clears everything.
- **Fix: crash when the waiting sound was "Droid burble" on a real watch.** Apple Watch's `Int` is 32 bits, so a constant written `1 << 53` evaluated to 0 on the watch (it was correct on the Mac and simulator). The random generator then produced infinite values, and converting them to an integer crashed the app. The constant is now written out as a number, and any style's output is also checked for non-finite values.
- **Waiting sound now shares the listening engine.** In 0.5.0 it started a second audio engine beside the microphone engine, a likely cause of the watch freezing while waiting for a reply (not confirmed: it happened once on a 49 mm Ultra). The sound now plays through the same engine as the microphone, and only when it is set to Sound or Sound + haptic. The Settings preview still uses its own engine (no microphone is running then).
- **Default for While waiting is now Haptic** until the sound has been proven on watches. Switch to Sound or Sound + haptic in Settings > Modem to test it.

## 0.5.0 (build 1) — 2026-12-18
- **Waiting feedback.** While the sending watch waits for the receiver's reply it can now play a quiet low sound, tap the wrist, do both, or do nothing (Settings > Modem > While waiting, default Sound + haptic; "Preview waiting feedback" button). Four sound styles rotate in random order, and none repeats until all four have been used (shuffle bag; the first of a new round also differs from the last of the old one): Electronic purr + chirrup, Electronic purr, Droid burble, Droid hum. Samples of all six candidates are in `Samples/WaitingSounds/`.
- The sound is rendered to stay below the lowest modem tone (start tone minus 150 Hz, harmonics included) and stops the moment the reply's preamble is heard, so it should not disturb decoding. **Needs real-watch testing**: playing a sound while the microphone is on is new, and the watch speaker is weak at low pitch. If decoding gets worse, set While waiting to Haptic or Off.
- Open-source structure: `Shared/Modem/Law5WaitingSounds.swift` is self-contained (Foundation only). Add a style by writing a `WaitingSoundStyle` struct and appending it to `WaitingSounds.all`. `App/Audio/WaitingFeedback.swift` plays them (haptic type and pace are two constants at its top). Each wait is logged ("Waiting sound" + style name).

- Docs and samples (no app change): `CONTRIBUTING.md`, `docs/release-notes-v0.5.0.md`, README sections "Hear it" and "Use it in your own watch app", and a simulated stereo session recording in `Samples/` (left = sender, right = receiver) with a timeline and decode check.

## 0.4.0 (build 1) — 2026-12-17
- **Equalizer and x / y progress.** Send and Listen show a HUD equalizer (14 bands, 400 Hz–4 kHz) with a progress bar and "x / y bytes". Send: under the Stop Sending button; it shows the speaker while sending and the microphone while getting the reply. Listen: above the microphone meter, in the same card. The decoder now reports how many symbols of the incoming frame it has demodulated, so received bytes count up once the length byte is decoded.
- **Status in the title.** The title beside the back button is now the status. Listen: Ready, Receiving, Replying, Confirming, Done. Send: Ready, Sending, Getting reply, Confirming, Done. Also Error, Stopped (Listen) and No reply (Send).
- **Listen now starts a fresh session.** Opening Send or Listen from the home screen clears the previous session (it used to show the old confirmation or ask to accept the old message).
- The Accept screen (Listen) and the timer (Send) still open instantly, at the first decode and at the confirmation, as before.
- Uploaded to TestFlight as 0.4.0 (1). Not tested with real watches: the equalizer, progress and status changes follow live audio.

## 0.3.9 (build 1) — 2026-12-17
- New app icon: two watches (the left one about 20 % larger) with a thin white sound wave between them, on the Law 5 Ref pitch-green background. Used for both the iPhone app and the watch app.
- Renamed the Xcode project, scheme and targets from "New Project" to **"AudioSync Apple Watches"** (`AudioSync Apple Watches.xcodeproj`; watch target "AudioSync Apple Watches Watch App"). Bundle IDs are unchanged, so TestFlight and installed copies are unaffected. Manifest file renamed to `AudioSyncAppleWatches-0-3-9-manifest.md`.

## 0.3.8 (build 1) — 2026-12-17
- **Send once, resend until confirmed.** A message is now sent as a single copy (Repeats default 1; an earlier saved setting of 2 is moved to 1 once). The sender listens right after the copy. If the receiver confirms, the closing signal is sent and the message is never sent again. If no confirmation arrives within 9 seconds, or the receiver reports an error, the sender sends the message again, up to **5 attempts** in total (new Settings > Modem > Attempts, 1–8). The Send screen shows "Attempt n of N", has a Stop Sending button, and reports "No confirmation after n attempts" if all fail. Leaving the Send screen stops sending.
- **Checksum error report (NACK).** If the receiver sees a clear preamble but the checksum fails, and no further copy starts within 1.2 s, it plays a short error signal (a confirmation marked "error", flag bit 4). The sender stops waiting and resends immediately instead of timing out. The error signal is not sent when the receiver already has the message, nor for noise alone (preamble score under 0.6): in Mac tests, noise alone never produced a frame, and a frame spoiled by interference reported a preamble score of 0.98.
- **Lost confirmation.** If the receiver already has a message and the same message arrives again, it confirms again (the sender evidently never heard the first confirmation). Replies to any earlier attempt still count, because the sender remembers the checksum of every copy it sent.
- Mac tests: error signal decoded 30 of 30 (clean and noisy); three-step handshake still 30 of 30. The resend loop itself needs real watches: it relies on the microphone and speaker.

## 0.3.7 (build 1) — 2026-12-17
- New handshake-complete sound, built from tones on the watch (`Shared/Modem/Law5R2Sound.swift`, no audio file): about 1.8 s of rapid R2-style chirps and chords followed by a 0.7 s arching whistle (1600 → 2200 → 1600 Hz). Both were modelled on a reference recording of R2-D2 sounds: the code is a score of 38 tones (277 breakpoints) traced from that recording's strongest tones; the whistle follows its measured pitch and volume curve.
- Settings > Modem: **Confirm sound** (R2 code + whistle, the new default, or Whistle only, the 0.3.1 sound) and **Preview confirm sound**.
- Both watches play the chosen sound only after their microphones are off (sender after hearing the confirmation, receiver after hearing the closing signal), so it cannot disturb decoding.

## 0.3.6 (build 1) — 2026-12-17
- The silent-mode check scale now matches the modem's own tones. It is a C-major do-re-mi scale that keeps going through each octave, from the scale note nearest the lowest tone to the one nearest the highest. With the default settings (1200–3450 Hz) that is D6 up to A7: 12 notes, 1175–3520 Hz, about 3 s. It follows the Start tone, Tone spacing and Bits/symbol settings. It was C5–C6 (523–1047 Hz). The Log's "Sound test" entry records the note count and range.

## 0.3.5 (build 1) — 2026-12-17
- Renamed the app from "AudioSynch Apple Watches" to **"AudioSync Apple Watches"** (watch and iPhone display name, watch home title "AudioSync", iPhone title, log header, README, manifest file name `AudioSyncAppleWatches-0-3-5-manifest.md`). Bundle IDs and internal target names are unchanged. The GitHub repository and the App Store Connect app record still carry the old spelling.
- The pause-filling whistles and clicks are back to the 0.3.1 pitch (whistle about 456–960 Hz, click pings 1800–3600 Hz): the octave-lower version from 0.3.3 was almost inaudible on the watch speaker. Mac loopback re-run: 30 of 30 handshakes, 90 of 90 data copies. `Samples/Law5-R2-style-sample.wav` regenerated.

## 0.3.4 (build 1) — 2026-12-17
- Fixed a build error that only appears when archiving for a real watch (its processor uses 32-bit integers): a constant in the click generator overflowed. Simulator builds did not catch it.
- Removed the Pitch (Octave lower) setting added in 0.3.2, because the listening watch cannot tell which pitch the sender used (it would have to run two decoders at once, doubling the decoding work and battery use), so both watches had to be set the same by hand. The octave-lower R2 filler tones from 0.3.3 stay. Start tone range is back to 800–2000 Hz, and the octave-lower sample file is deleted. Settings saved by 0.3.2 or 0.3.3 builds that chose Octave lower were never uploaded to TestFlight.

## 0.3.3 (build 1) — 2026-12-17
- The whistles and clicks that fill the pauses are an octave lower than in 0.3.1: the whistle sweeps about 228–480 Hz (was 456–960 Hz) and the click pings are 900–1800 Hz (was 1800–3600 Hz). They no longer move with the Pitch setting, so they stay in that range whether the data tones are Normal or Octave lower. The watch speaker is weak below about 300 Hz, so the whistle may sound thin or quiet on a real watch.
- Mac loopback re-run: 30 of 30 three-step handshakes and 90 of 90 data copies; the Octave lower data pitch at 40 ms symbols still decodes 12 of 12 at every noise level, the same as Normal.
- Samples regenerated: `Samples/Law5-R2-style-sample.wav` (Normal data tones) and `Samples/Law5-R2-style-sample-octave-lower.wav`, both with the new filler.

## 0.3.2 (build 1) — 2026-12-17
- Settings > Modem > **Pitch: Octave lower** (default stays Normal). It sets the start tone to 600 Hz and the tone spacing to 75 Hz, halves the chirp pitch, and stretches symbols to at least 40 ms; going back to Normal restores 1200 Hz, 150 Hz and 30 ms. Mac loopback: at 30 ms the half-spaced tones cannot be told apart (0 of 12 decoded), at 40 ms and 50 ms 12 of 12 decoded, clean and noisy. A message takes about a third longer. Both watches must use the same pitch. The watch speaker is weaker at the bottom of this range, so real-watch range needs testing. Listen: `Samples/Law5-R2-style-sample-octave-lower.wav`.

## 0.3.1 (build 1) — 2026-12-17
- **R2 pauses.** With "R2-style sound" on, silent pauses are filled: a pause of 0.25 s or more gets a low, warbling whistle (below the modem band, so the decoder ignores it), and a shorter pause gets a few dry clicks. This covers the lead-in before the first copy (now a 0.6 s whistle), the gap between copies (a whistle at the default 400 ms) and the tail after the last copy (clicks). Whistle direction alternates between copies.
- **Handshake whistle on both watches.** When the sender hears the confirmation it sends a short closing signal (a confirmation marked "final", one copy, about 2.3 s) and then plays a distinctive happy whistle (swoop up, three chirps, long wobbling fall, about 1.6 s). The receiving watch listens for the closing signal after its confirmation and plays the same whistle when it hears it, so the receiver's whistle means the sender really got its confirmation. If the closing signal is lost, the receiver shows "Confirmation sent" after 15 s and stays silent. A sender running an older version simply never sends it.
- Playback start is now scheduled 0.35 s ahead instead of 0.8 s (the lead-in whistle covers the difference) and is lengthened automatically when building a large table's audio takes longer.
- Mac loopback: 30 of 30 three-step handshakes (data, confirmation, closing signal) and 90 of 90 data copies decoded, clean and noisy, with the new whistles and clicks in the pauses. Samples to listen to: `Samples/Law5-R2-style-sample.wav` (data, then confirmation) and `Samples/Law5-handshake-confirmed-whistle.wav`. I have not heard them myself and they have not been played on a watch yet.

## 0.3.0 (build 1) — 2026-12-17
- **Custom data tables.** The iPhone app is now a table editor: each table is a list of rows with a label (column 1) and a value (column 2). Row types: text, count-up timer, count-down timer. Tables sync to the paired watch with WatchConnectivity. The watch's Send screen has a Table picker; the receiving watch shows the sender's labels and values.
- Two built-in tables: **Law 5 Referee (default)**, which keeps the existing compact Law 5 settings and match-state encoding, and **Demo: variety of data**.
- Timer screen for tables: the first timer row is the main clock, the second timer row is the secondary clock. With no timer rows the main clock shows the time of day and the secondary line shows the date. Remaining rows are listed below.
- New packet type for tables (`Shared/Modem/Law5TablePacket.swift`, flag bit 2): text rows plus timer rows whose running anchors are shifted by the measured clock offset on receipt, just as the Law 5 match state is. Maximum payload raised from 90 to 200 bytes; up to 40 rows. Airtime is about 0.12 s per byte per copy at the default 30 ms symbols, so the editor shows the size and the time per copy.
- Modem sources moved to `Shared/Modem/` and now build into both the iPhone and watch apps, along with the shared table model (`Shared/DataTable.swift`) and sync (`Shared/TableSync.swift`).
- Mac loopback: table frames of 85 B and 159 B decoded 2 of 2 copies, clean and with noise. Table sync between a real iPhone and watch, and table transmission between two real watches, are not tested yet. The iPhone UI was compiled but not viewed in the simulator.

## 0.2.6 (build 1) — 2026-12-17
- Renamed the app to "AudioSynch Apple Watches" (display name on the watch and iPhone, home title "AudioSynch", iPhone splash, log header, changelog, manifest file name). Bundle IDs and internal target names are unchanged so the TestFlight app record keeps working.
- Timer screen: the period name no longer sits in the navigation title. It is now the first item of the scrolling area, above the Stoppage indicator; the pinned header is only the clock.

- Open source: published on GitHub under the MIT license (added `LICENSE` and `README.md`). The local folder path and App Store Connect ID were removed from the changelog, including its history.

## 0.2.5 (build 1) — 2026-12-17
- Timer screen: the period name is now the screen title and the main clock is pinned at the top with the period length beside it ("12:41.0 / 40:00"), with minimal padding; the separate "of 45:00" line is gone. The clock turns orange during a stoppage.
- Timer screen (both watches): a summary of every setting sent or received (format, half length, 2nd half, halftime, extra time, break, break interval, stoppage mode, must end by) below the stoppage button.
- Sending watch switches to the Timer as soon as the confirmation sound is heard. The listening watch already switched when Accept was tapped.

## 0.2.4 (build 1) — 2026-12-17
- Accept screen: Accept and Decline moved to the top; "Accept?" is a flush-left heading row (watchOS cannot centre the system title).
- Timer screen (both watches): new "New Session" button clears the timer, everything received and the send status, then returns Home ready for a fresh sync. Settings and the log are kept.
- Send screen: the Silent Mode note is now a button, "Silent mode can't be detected. Tap and listen." It plays a do-re-mi-fa-sol-la-ti-do scale so you can hear whether Silent Mode is off (new `App/Audio/ScaleTone.swift`).

## 0.2.3 (build 1) — 2026-12-16
- Diagnostics for an unexpected transmission seen in the simulator: each transmission now writes a "Start Send" / "Start Send ACK" log entry before playing, with its trigger (Transmit button + scenario, or auto reply to message #n) and the app state (active / inactive / background). Log keeps 40 entries (was 20).

## 0.2.2 (build 1) — 2026-12-16
- Send screen: Transmit at the top, Open Timer directly below it (shown whenever a timer exists), then status, warnings and scenario options.
- Listen screen order: Status, Review & Accept, Mic level, result details, warnings, Listen Again.
- Timer screen (both watches): "Reset Timer" restarts the current period at 0:00 now and clears stoppage, after a confirmation.

## 0.2.1 (build 1) — 2026-12-16
- iPhone splash screen shows "Version x (build n)" and "Built <date, time>". The build time comes from a new "Stamp Build Date" run-script phase on the iPhone target that writes `BuildInfo.plist` into the app (UTC, shown in local time); `ENABLE_USER_SCRIPT_SANDBOXING` is off for that target.

## 0.2.0 (build 1) — 2026-12-16
- **Confirmation handshake.** Every copy now carries its index and the copy count (protocol version 2). After the sender's last copy the receiving watch plays a short ACK (message counter + CRC-16 of the frame it decoded, ~4 s) and the sender listens for it immediately after its own burst ends. The Send screen shows "Listening for confirmation…", then "Confirmed by receiver" (counter and CRC both match a copy it sent) or "No confirmation" after 14 s. The receiver keeps listening for the remaining copies so the ACK never collides with the sender's audio. The Accept screen still appears at once; the ACK means "received intact", not "accepted".
- Settings: stepper rows replaced by compact − / + rows (watchOS Steppers ignored the font size) and text size capped at Small for the screen, so large system text sizes no longer blow it up.
- Home: version/build line has no extra padding.
- Mac loopback: 30/30 data + ACK round trips (clean and noisy) with matching CRC and copy indices.

## 0.1.1 (build 2) — 2026-12-16
- "R2-style sound" option (default on): phase-continuous glides between tones, light vibrato, a second harmonic, and a rising chirp after each copy. Decoder analyses the middle 60% of each symbol (was 70%). Mac loopback: 96/96 bursts decoded. Sample: `Samples/Law5-R2-style-sample.wav`.
- Settings screen: smaller text for the Modem section plus a description under each setting. Home screen shows version and build.
- Saved modem settings reset once because the settings format gained a field.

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
