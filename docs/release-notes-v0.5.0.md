# AudioSync Apple Watches v0.5.0

Send a match setup and clock from one Apple Watch to another using sound, with no Bluetooth, Wi-Fi or cell connection. Experimental: tested on a few watches, and your results are welcome.

## What's new

- **Waiting feedback.** While the sending watch waits for the receiver's reply, it can play a quiet low sound (an electronic purr, a purr with a chirrup, a droid burble or a droid hum), tap your wrist, do both, or do nothing. The sounds take turns in random order and none repeats until all have played. Change it in Settings > Modem > While waiting.
- **Live display.** The Send and Listen screens show an equalizer, an "x / y bytes" progress bar and a status in the title (Ready, Sending or Receiving, Replying or Getting reply, Confirming, Done).
- **Fresh sessions.** Tapping Send or Listen on the home screen always starts a new session.
- **New app icon** and a clearer project name: AudioSync Apple Watches.
- **For developers:** waiting sounds are pluggable (`Shared/Modem/Law5WaitingSounds.swift`), and the README now explains how to use the modem in your own watch app. A simulated stereo recording of a whole session is in `Samples/`.

## Known limits

- The waiting sound plays while the microphone is on. It is built to stay below the data tones and stops when the reply starts, but it needs real-watch testing. If replies stop decoding, set While waiting to Haptic or Off.
- The watch speaker is weak at low pitch, so the waiting sound may be faint.
- Not an App Store product; distributed through TestFlight.

Full history: [`changelog.md`](../changelog.md).
