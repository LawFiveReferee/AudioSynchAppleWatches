# Simulated stereo session

`Simulated-session-stereo.wav` (and the smaller `.m4a`) is a made-up session built with this project's own encoder, R2-style sounds and waiting sounds. **Left channel = the sending watch's speaker. Right channel = the receiving watch's speaker.** Use headphones. It is idealised: each channel is the clean output of one watch, with no room, microphone or distance effects, so it shows the order and the sounds of a session, not real-world signal quality. Length about 28 s. Settings: app defaults (R2-style on, one copy, volume 80%).

## Timeline

| Time | Channel | What happens |
| --- | --- | --- |
| 1.0 s | Left | Sender, attempt 1 of 5: message #7 (Adult 90, 1st half in progress). |
| 6.6 s | Left | Waiting for the reply, with the "electronic purr + chirrup" waiting sound. The wait is shortened to 4 s here; the app waits 9 s. Nobody answers (the receiver did not hear it). |
| 11.0 s | Left | Attempt 2: the same message again. |
| 16.6 s | Left | Waiting again, with a different style ("droid burble"), until the reply starts. |
| 16.9 s | Right | Receiver replies with the confirmation (two copies). |
| 21.9 s | Left | Sender heard the confirmation and sends the closing signal. |
| 24.0 s | Right | Receiver heard the closing signal: R2 chirps and whistle. |
| 24.4 s | Left | Sender: R2 chirps and whistle. |

## Decode check

The recording was decoded with the project's decoder (`Law5Decoder`) as a check that it is a valid session:

| Heard by | Time | Decoded |
| --- | --- | --- |
| Receiver (left channel) | 5.97 s | message #7, quality 96%, SNR 28 dB |
| Receiver (left channel) | 15.96 s | message #7 again (this simulation decodes both attempts; the story above says the receiver missed the first) |
| Receiver (left channel) | 23.81 s | closing signal |
| Sender (right channel) | 18.77 s and 20.74 s | confirmation, CRC echo matches |
| Sender (right channel, plus its own waiting sound at 10 dB louder) | 18.77 s and 20.74 s | confirmation decoded with the same quality |

The last row is a quick check that the waiting sound does not stop the decoder from reading the reply. It is a clean software test, not a replacement for testing on real watches.

## Making your own

The recording was produced by a small program that links `Shared/Modem/*.swift`. It builds the message and replies with `Law5Encoder.makeBurst`, mixes in the waiting sounds from `WaitingSounds`, and writes a stereo WAV.
