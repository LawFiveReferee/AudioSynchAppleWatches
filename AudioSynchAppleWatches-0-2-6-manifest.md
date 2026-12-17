# AudioSynch Apple Watches — UI Manifest (v0.2.6 build 1)

Layout is dynamic SwiftUI. Coordinates are approximate for a 46 mm watch (≈208×248 pt, safe-area insets ≈ 8 pt sides, nav bar ≈ 32 pt at top). Rows in `List` are full width (x 0, w ≈ 208 minus list inset 8 each side → w ≈ 192), default row padding ≈ 8 pt vertical, height ≈ 44 pt unless noted.

## Home (ContentView) — NavigationStack, List, title "AudioSynch"
| Object | Position | Size | Notes |
|---|---|---|---|
| Send row (speaker icon) | x8, y≈40 | 192×44 | NavigationLink |
| Listen row | y≈88 | 192×44 | |
| Settings row | y≈136 | 192×44 | |
| Log row | y≈184 | 192×44 | |
| Match Timer row | below, only when a timer is active | 192×44 | |

## Send — List
- Default scenario is now "Full data set (max)": all 8 settings fields differ from the format default and the full match state (2nd half, active stoppage, accumulated stoppage and paused time) is sent. Format/stoppage/demo toggles are hidden for it except the Format picker.
- Warnings (dynamic, footnote, yellow): volume low, route not speaker, mic denied; always a grey Silent-Mode note.
- Section Scenario: Scenario picker, Format picker, "Paused-clock stoppage" toggle, "Demo settings delta" toggle (last three hidden for "Current timer (live)"). Each row 192×44.
- Section: Transmit button (full-width row), then status: preparing text / ProgressView (192×~8) / "bytes sent / total" / airtime / "Sent" label.
- "Open Timer" button after completion.

## Listen — List
- Warnings.
- Mic level meter: capsule, height 10, full row width (≈176), green→red above 90 %.
- Status label: Waiting / Receiving / Decoded / Checksum failed; error and failure count in footnote.
- Result section (after decode): format + counter + phase, quality/SNR, clock offset, "Review & Accept" button (auto-navigates to Accept).
- Listen Again / Stop button.

## Accept — List, title "Accept?"
- Sections: Format (headline), Changed settings (footnote list or "None"), Match state (phase headline, stoppage mode, in-stoppage flag, stoppage so far, offset).
- Accept (green) and Decline buttons, 192×44 each.

## Match Timer — ScrollView in TimelineView (0.1 s)
VStack, spacing 6, centered, width = full:
1. Phase label: headline, tint, h≈22
2. Clock: system 40 pt semibold rounded monospaced, minimumScaleFactor 0.6, h≈48, format m:ss.t
3. "of mm:ss" target: footnote
4. "Stoppage" orange label when active
5. Stoppage total (footnote, monospaced), mode (caption2), offset applied (caption2)
6. Start/End Stoppage button: full width ≈192×44 (orange / green)

## Log — List
- Share/Copy Summary (ShareLink), Clear, calibration status, then up to 40 entries (caption2, monospaced); "Start Send" / "Start Send ACK" entries show "trigger: …· app active/inactive/background" in the note; otherwise kind+time, bytes+CRC, decode ms, airtime, quality/SNR, FEC fixes, offset before, after calibration, Δ vs last, note.

## Settings — Form
Calibration toggle; steppers (bits/symbol 2–4, tone spacing 50–300 Hz, symbol 25–150 ms, start tone 800–2000 Hz, repeats 1–5); volume slider 0.1–1 with speaker icons; summary (net bit/s, band, airtime per copy); Reset button.

## iPhone companion (build 3) — `iPhoneApp/iPhoneApp.swift`
Single screen, VStack spacing 12, centered, padding 16 (dynamic): SF Symbol `applewatch.radiowaves.left.and.right` 56 pt (≈56×56, tint), title "Law5 Audio Sync" (title2 bold), secondary multi-line text explaining the app runs on Apple Watch, then (footnote, secondary, 8 pt above) two centered lines: "Version x (build n)" and "Built <abbreviated date, time>". Exists only so TestFlight can deliver the watch app.

## Layout changes in v0.2.2
- Send: top section = Transmit, Open Timer (when a timer exists), progress/confirmation rows; then warnings; then Scenario section.
- Listen order: Status, Review & Accept (after a decode), Mic level, Result, warnings, Listen Again/Stop.
- Timer: below Start/End Stoppage, a full-width red "Reset Timer" button (≈192×44) with a confirmation dialog.

## Changes in v0.2.3
- Log: every transmission now logs a "Start" entry first, with its trigger (Transmit button + scenario, or auto reply to message #n) and the app state. Log keeps 40 entries (was 20). No layout changes.

## Changes in v0.2.4
- Accept: first row is a flush-left "Accept?" heading (headline, accent colour, leading padding 12, row inset top −28, no background; the system nav title is empty because watchOS cannot centre or reposition it). Directly below: Accept and Decline buttons (each ≈192×44), then Format, Changed settings, Match state.
- Timer: after Reset Timer, a full-width red "New Session" button (≈192×44, always shown) with a confirmation dialog "End this session?" (Clear and Start New / Cancel). Clears timer, received data and send status, then returns Home.
- Send: the Silent Mode note is now a tappable footnote-size button row (bell.slash icon): "Silent mode can't be detected. Tap and listen." Plays a 3.5 s do-re-mi-fa-sol-la-ti-do scale; shows "Playing do-re-mi…" while playing; disabled while transmitting or listening.

## Changes in v0.2.5 — Timer screen (replaces earlier Timer description)
- Navigation bar: back button (leading) and system time; the nav title is the period name (e.g. "1st Half", accent colour, top right under the time).
- Pinned header (does not scroll), directly under the nav bar, full width, vertical padding 0: HStack baseline-aligned, centred, 4 pt spacing: main clock (36 pt semibold rounded monospaced, orange while in stoppage, scales to 50%) then "/ 40:00" (caption2 secondary).
- Scrolling area, centred column, spacing 4: "Stoppage" label when in stoppage (footnote), "Stoppage total m:ss.t" (footnote, updates every 0.1 s), stoppage mode (caption2), "offset applied" (caption2, received only), Start/End Stoppage (≈192×44), then the settings summary, then Reset Timer and New Session (≈192×44 each).
- Settings summary (caption2, 6 pt side padding, label left secondary / value right): heading "Settings sent" or "Settings received", then Format, Half length, 2nd half, Halftime, Extra time, Break, Break every, Stoppage, Must end by.
- Send: when the confirmation sound is heard the app switches to the Timer. Accept (Listen side) already switches to the Timer.

## Changes in v0.2.6
- Timer screen: navigation title is empty (nav bar shows only the back button and system time). The pinned header is just the clock with the period length beside it. The period name ("1st Half", headline, accent colour) is now the first item at the top of the scrolling area, above the "Stoppage" indicator.
- Home title is now "AudioSynch". App name (home screen / iPhone / Info.plist display name): "AudioSynch Apple Watches". iPhone splash title: "AudioSynch Apple Watches".
