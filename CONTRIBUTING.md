# Contributing

Thank you for looking at AudioSync Apple Watches. This is a small experimental project, and help is welcome, especially real-watch test results.

## The most useful thing you can do: test on real watches

The simulator has no microphone input, so the audio link can only be judged on real hardware. If you try it, please open an issue with:

- the watch models (sender and receiver) and watchOS versions,
- the distance and surroundings (quiet room, referee's room, pitch side),
- the Settings you used (bits per symbol, tone spacing, symbol length, start tone, waiting feedback),
- what happened, and the Log screen entries (quality, SNR, checksum result) if you can copy them.

## Reporting a bug

Open an issue with what you did, what you expected and what happened. For decoding problems, the Log screen entries are the most helpful detail.

## Suggesting or making a change

1. Open an issue first for anything bigger than a small fix, so we can agree on the approach.
2. Fork the repository and make your change on a branch.
3. Build both targets (the iPhone app and the watch app) and make sure they compile.
4. Describe what you changed and why in the pull request, and say how you tested it (simulator only, or on real watches).

## Code layout and conventions

- `Shared/Modem/` is the modem. It stays free of UI code and of third-party dependencies so that other projects can copy it. Please keep it that way.
- `App/` is the watch app, `iPhoneApp/` is the iPhone companion. See the README for the folder guide.
- Match the style of the surrounding code: small files, short comments that explain why.
- If your change alters what a screen looks like, update the UI manifest (`AudioSyncAppleWatches-<version>-manifest.md`). If it changes behavior, add an entry to `changelog.md`.

## Adding a waiting sound

The sound the sending watch plays while it waits for a reply is pluggable. See "Waiting feedback" in the README. New styles must keep every frequency below the `ceilingHz` they are given, so they cannot collide with the data tones.

## Using the project in your own app

The code is MIT licensed (see `LICENSE`). You may copy `Shared/Modem/` into your own app. Credit is appreciated but not required.

## Conduct

Be kind and assume good intent. Referees are used to disagreement; keep it about the code and the tests.
