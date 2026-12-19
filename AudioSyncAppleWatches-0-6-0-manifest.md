# AudioSync Apple Watches — UI Manifest (v0.6.0 build 1)

Layout is dynamic SwiftUI. Coordinates are approximate for a 46 mm watch (≈208×248 pt, safe-area insets ≈ 8 pt sides, nav bar ≈ 32 pt at top). Rows in `List` are full width (x 0, w ≈ 208 minus list inset 8 each side → w ≈ 192), default row padding ≈ 8 pt vertical, height ≈ 44 pt unless noted.

## Home (ContentView) — NavigationStack, List, title "AudioSync"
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
- Send: the Silent Mode note is now a tappable footnote-size button row (bell.slash icon): "Silent mode can't be detected. Tap and listen." Plays a do-re-mi scale that covers the modem's tone range (D6–A7, 12 notes, about 3 s, at the default settings); shows "Playing do-re-mi…" while playing; disabled while transmitting or listening.

## Changes in v0.2.5 — Timer screen (replaces earlier Timer description)
- Navigation bar: back button (leading) and system time; the nav title is the period name (e.g. "1st Half", accent colour, top right under the time).
- Pinned header (does not scroll), directly under the nav bar, full width, vertical padding 0: HStack baseline-aligned, centred, 4 pt spacing: main clock (36 pt semibold rounded monospaced, orange while in stoppage, scales to 50%) then "/ 40:00" (caption2 secondary).
- Scrolling area, centred column, spacing 4: "Stoppage" label when in stoppage (footnote), "Stoppage total m:ss.t" (footnote, updates every 0.1 s), stoppage mode (caption2), "offset applied" (caption2, received only), Start/End Stoppage (≈192×44), then the settings summary, then Reset Timer and New Session (≈192×44 each).
- Settings summary (caption2, 6 pt side padding, label left secondary / value right): heading "Settings sent" or "Settings received", then Format, Half length, 2nd half, Halftime, Extra time, Break, Break every, Stoppage, Must end by.
- Send: when the confirmation sound is heard the app switches to the Timer. Accept (Listen side) already switches to the Timer.

## Changes in v0.2.6
- Timer screen: navigation title is empty (nav bar shows only the back button and system time). The pinned header is just the clock with the period length beside it. The period name ("1st Half", headline, accent colour) is now the first item at the top of the scrolling area, above the "Stoppage" indicator.
- Home title is now "AudioSync". App name (home screen / iPhone / Info.plist display name): "AudioSync Apple Watches". iPhone splash title: "AudioSync Apple Watches".

## Changes in v0.3.0 — custom data tables

### iPhone app (replaces the one-screen splash)
- **Tables list** (NavigationStack, large title "AudioSync", `+` New Table at top right). Section "Tables": one row per table (name, subtitle with row count or "Built in"), swipe to delete user tables. Section "Apple Watch": Paired, Watch app installed, Tables last sent. Section "About": Version (build), Built date/time, one-paragraph description.
- **Table editor** (List, inline title, Edit button top right for reorder/delete): Name field; "Rows" section with a caption row "Label | Value" then one row per record: HStack, spacing 8 — label field (flexible, column 1), value field or timer-length stepper (flexible, column 2), type menu icon 28 pt wide (Text / Count-up timer / Count-down timer); "Add Row" button; footer explaining that timer rows go first (first = main clock, second = secondary clock; none = time of day and date). "Size" section: rows, payload bytes of 200, seconds per copy at the default speed, warnings. Duplicate and Delete Table buttons.
- **Built-in tables** open read-only with "Duplicate to Edit": "Law 5 Referee (default)" (the existing Law 5 settings and match state) and "Demo: variety of data" (count-down 20 min "Clock", count-up "Since goal", then Home, Away, Score, Field, Referee, Weather).

### Watch
- **Send:** new "Data" section with a Table picker (built-ins plus tables synced from the iPhone). Law 5 table: Scenario options as before. Other tables: one footnote row "n rows · b bytes · about s s per copy", red warning when too large (Transmit is then disabled).
- **Accept:** "Accept?" heading, Accept and Decline, then either the Law 5 details or the table rows (label above value, timers described).
- **Timer (table mode):** pinned header = first timer row (countdown shows remaining, "/ length" beside it, red at zero) or the time of day when the table has no timer. Scrolling area: first timer's label (or "Time of day") in headline accent; then the second timer row (label left, value right, footnote) or today's date; offset note; "Data sent/received" list (label left secondary, value right, caption2; further timer rows keep running); Reset Timer (restarts all timers) when the table has timers; New Session.
- **Timer (Law 5 table):** unchanged from v0.2.6.

## Changes in v0.3.1 — sound
- No layout changes. The Listen screen's confirmation status line (footnote, under the Listen status) can now also read "Waiting for sender's final signal" and "Handshake complete" (green).
- Sound only: R2-style pauses and the handshake whistle (see changelog).

## Changes in v0.3.2
- (Superseded in v0.3.4: the Pitch row was removed again.)

## Changes in v0.3.3
- No layout changes. Sound only: the pause-filling whistles and clicks are an octave lower.

## Changes in v0.3.4
- Settings, Modem section: the "Pitch" row is removed; Start tone is back to 800–2000 Hz. No other layout changes.

## Changes in v0.3.6
- Send, silent-mode button: no layout change; the scale it plays now follows the modem's tone range (see changelog).

## Changes in v0.3.7
- Settings, Modem section, after "R2-style sound": "Confirm sound" (Picker: R2 code + whistle / Whistle only, caption description) and a "Preview confirm sound" button (play icon, full-width row) that plays the selected sound on the spot.

## Changes in v0.3.8 — send once, resend until confirmed
- Send: while a message is being sent or waiting for its reply, the first row is a red full-width "Stop Sending" button (stop icon) instead of Transmit. Under "Sent": footnote lines "Attempt n of N" (orange, from the second attempt), then either "Listening for confirmation…" / "Sending again…" (spinner + level meter), "Confirmed by receiver", or "No confirmation after n attempts. Send again." with a secondary "Last attempt: …" line.
- Settings, Modem: Repeats default 1 (description rewritten) and a new "Attempts" stepper row (1–8, default 5) directly below it.
- Listen: the confirmation status line can also read "Reported a checksum error".

## Changes in v0.3.9 — new app icon and project rename
- App icon (1024×1024, shared by the iPhone and watch icon sets): Law 5 Ref pitch-green radial background (centre #1CA612 at (512, 480) → #0A7E0C → #014F0E at radius 760, sampled from the Law5RefWatch icon). Large watch on the left: case 252×314 centred at (204, 512). Small watch on the right: case 210×262 centred at (820, 512). Each watch has a white case, a near-black screen inset 9 % of the case width, a light-green five-bar waveform on the screen, a translucent white band above and below (62 % of case width) and a crown on the right edge. Between them, centred at x ≈ 522, y 512: seven white rounded bars 14 wide, gap ≈ 33.7 (overall width 300, unchanged), heights 63/135/225/306/225/135/63.
- No screen layouts changed. The Xcode project, scheme and targets are now named "AudioSync Apple Watches" (watch target "AudioSync Apple Watches Watch App").

## Changes in v0.4.0 — activity display, status title, fresh sessions
- **Navigation title = status.** On Send and Listen the title beside the back button now shows the session status instead of "Send"/"Listen". Listen: Ready · Receiving · Replying · Confirming · Done (also Error, Stopped). Send: Ready · Sending · Getting reply · Confirming · Done (also No reply, Error).
- **Activity card** (List row, full width ≈192, padding 4 vertical, content top to bottom): equalizer, 14 capsules, spacing 2, height 34 pt, green, driven by 14 log-spaced bands (400 Hz–4 kHz); progress bar (full width, green); caption row (footnote-2) "Sending / Reply / Receiving" left, "x / y bytes" right.
  - Send: first Section, directly under the Stop Sending (or Transmit) button, above Open Timer. Shows the speaker while sending and the microphone (reply bytes) while getting the reply.
  - Listen: first Section, above everything else. The microphone level meter (capsule, height 10, with a mic icon) is inside the same card, under the progress line.
- Navigation is unchanged: Accept opens at the first decode, the Match Timer opens when the confirmation is heard.
- Tapping Send or Listen on the home screen starts a new session (previous status, message, confirmation and progress are cleared). Going back from Accept or Timer keeps the screen's state.

## Changes in v0.5.0 — waiting feedback
- Settings > Modem, after "Confirm sound" and its preview button, before "Volume": **While waiting** (Picker: Off / Sound / Haptic / Sound + haptic, default Sound + haptic, caption describing it) and a **Preview waiting feedback** button (play icon, becomes "Stop preview" with a footnote line naming the style while it runs; about 6 s).
- No other layout changes. While the sender waits for the reply (status "Getting reply") it plays one of four quiet low sounds and/or taps the wrist about every 1.4 s; both stop when the reply's preamble is heard or the wait ends.

## Changes in v0.5.1 — no Accept screen, waiting-sound fixes
- **Accept screen removed** (heading, Accept/Decline buttons and the details list are gone). When the listening watch decodes an intact message it loads it into the timer and opens the Match Timer at once (the navigation stack is replaced, so Back returns to the home screen). The timer already shows the received data ("Data received" summary for tables, the settings summary for Law 5). The confirmation handshake carries on in the background. The Listen screen no longer has a "Review & Accept" button. Earlier Accept descriptions above are historical.
- Settings > Modem > While waiting now defaults to **Haptic**.

## Changes in v0.5.2 — iPhone app lists both watches
iPhone Tables list (`TableListView`, grouped List, full width; row insets and padding are the system defaults), top to bottom: "Tables" section, then the watch sections, then "About". The old "Apple Watch" section (Paired, Watch app installed, Tables last sent) is replaced by:
- **One section per watch**, the active (paired) watch first, then every other watch that has reported in. Section header: watch icon + title (headline) on the left, "Active" (green) or "Inactive" (grey) on the right, and under it the model line (footnote, grey) when the watch has a custom name. A watch with no custom name is titled "Apple Watch 49 mm Ultra" / "Apple Watch 40 mm".
- **Active watch rows** (LabeledContent, label left, value right): Status ("Paired, app installed" / "Paired, app not installed"), Connection ("Reachable now" in green / "Not reachable"; only when the app is installed), App version ("0.5.2 (build 1)").
- **Inactive watch rows:** Status ("Not paired", orange; swipe left to Forget), App version (as last reported by that watch).
- A paired watch that has not reported yet: one section "Active" with Status and a footnote asking to open AudioSync on the watch once. With no watch at all: section "Apple Watch", Status "No watch paired".
- A closing footer (footnote) explains that other watches are remembered from their last report, so their version can be out of date.
- "Tables last sent" is gone.

## Changes in v0.5.3 — clock offset limit and readout
- **Settings > Clock sync:** after "Calibrate clock offset", a new row "Ignore offsets over" (StepRow: title, − / + buttons, value in seconds, 1–30 s, default 2 s) with a caption.
- **Timer screen:** the offset caption (caption2, centred under the clock block, same place as before; Law 5 and table timers) now shows, for received data only: "offset +120 ms, not applied" (calibration off), "offset applied +120 ms", or "offset +6.1 s ignored (over limit)" in orange.

## Changes in v0.6.0 — sync values
- **Timer screen, both watches:** a new block "Sync values sent" (sending watch) or "Sync values received" (receiving watch), caption2 monospaced, label left and value right, 6 pt side padding, placed after the settings/data summary and before Reset Timer. Rows: "st · sender clock" (HH:mm:ss.SSS), receiver only "Arrived · my clock" and "Arrived − st" (ms), "et · elapsed at st", receiver only "Base" (arrival time, or st with clocks equal), "Now − base", and "et + (now − base)" (updates every 0.1 s).
- Settings > Clock sync > Calibrate clock offset: description rewritten; default is now Off.
