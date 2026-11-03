---
name: verify-tulipa
description: Drive Tulipa, the iOS app and its Home Screen widget, on a simulator of its own and keep proof of what a person would see. Use to prove that a change to the plate, the Widgets sheet, the widgets' views, the widget extension or the snapshot feed works in the real app, before opening or merging a PR that touches Apps/iOS, Apps/Widget, Apps/iOSUITests, RhythmKit's views or SnapshotFeed. The widget's timeline rules (midnight, old numbers) belong to verify-rhythm-widget.
---

# Verify Tulipa

Tulipa is the iOS app, whose one screen is the plate, and the widget extension, which draws the Home Screen and Lock
Screen widgets. Both read the day's snapshot that the Mac mini's hub publishes every 15 minutes and serves over the
tailnet. This skill builds both from the checkout, runs them on a new simulator that nothing else uses, drives them with
the `TulipaUITests` journeys the way a person taps, and keeps screenshots, accessibility trees and checks under
`shots/verify-tulipa/<time>/`.

The simulator boots headless: no window opens, so a run never takes over Juan's screen.

The feature map in `features/` lists every user-facing feature, its entry points and what proves it. Read
`features/README.md` before driving, then the feature's own file.

## Launch

```bash
.claude/skills/verify-tulipa/scripts/tulipa.sh launch
```

1. Refuses if this checkout's last run is still up.
2. Runs `xcodegen generate`.
3. Creates a simulator named `Tulipa Verify <time>` (an iPhone 18 Pro on the newest iOS runtime that has one;
   `TULIPA_DEVICE_TYPE` takes another device type id) and boots it headless.
4. Builds the app, the widget and the journeys, signed to run locally, into `.build/verify-tulipa`. That takes about
   3 minutes cold and seconds when nothing changed. The log goes to the evidence folder as `build.log`.
5. Installs Tulipa and opens it.
6. Ready means the app saved a snapshot it fetched from the mini (its `Caches/snapshot.json`), within 30 seconds. A
   new simulator has no saved snapshot, so ready proves a real fetch over the tailnet.

It prints `ready: Tulipa runs on <udid> with the snapshot of <asOf>` and the evidence folder.

It needs `Config.local.xcconfig` in the checkout. In a worktree, copy it in from `~/token-widget`, and never print it:
it holds the team and the mini's tailnet host. It also needs the hub publishing (`scripts/hub.sh status`) and an iOS
runtime with the device type (`xcrun simctl list devicetypes`).

## Doctor

```bash
.claude/skills/verify-tulipa/scripts/tulipa.sh doctor
```

Read-only. It prints an `ok`, `FAIL` or `note` line per check and exits 0 when nothing fails:

- The run's simulator is booted and named `Tulipa Verify`, so it's this skill's to drive.
- The installed app is the build in `.build/verify-tulipa`, and that build is from HEAD.
- The hub published within 20 minutes.
- The mini serves the snapshot over the tailnet. The host comes from `Config.local.xcconfig` and is never printed.
- The app's saved copy is the one the mini serves. An older copy is a note, not a failure: the app fetches only when it
  opens or is pulled down.

Run it first whenever anything looks off.

## Drive

```bash
.claude/skills/verify-tulipa/scripts/tulipa.sh journey plate         # about 30 s
.claude/skills/verify-tulipa/scripts/tulipa.sh journey widgets       # about 50 s
.claude/skills/verify-tulipa/scripts/tulipa.sh journey home-widget   # about 75 s; once per launch
.claude/skills/verify-tulipa/scripts/tulipa.sh shot <name>           # the simulator's screen, as <name>.png
```

Each journey is one test in `Apps/iOSUITests/TulipaJourneys.swift`, run with `xcodebuild test-without-building` on
the run's simulator. Each relaunches the app, so each fetches again. The tests find things by what a person reads: the
`Widgets` button, the sheet's `Close`, each page's name, the day's text, SpringBoard's `Edit Home Screen`. They never
use screen coordinates: the sheet's page turn drags across the how-to line it found by its words. The script exits
nonzero when a journey or its checks fail.

To add a journey, add a test that keeps each state with `keep(app, as:)`, add its name to `journey()` in
`scripts/tulipa.sh`, and map it in `features/`.

## Evidence

Everything goes to `shots/verify-tulipa/<time>/`. Git ignores `shots/`, and these files show real usage numbers, so
they stay out of git.

- `build.log` is the launch's build.
- `<journey>/` holds what the journey kept: `<state>.png` and `<state>-accessibility.txt` for each state, `result.txt`
  with the test case's outcome and any failed step, `checks.txt` with the script's checks, and `xcodebuild.log`.
  `raw/` holds the rest of the result bundle's attachments, such as the screen recording Xcode keeps on a failure.
- `<journey>.xcresult` is the whole result bundle. Open it in Xcode.
- `plate/app-snapshot.json` and `home-widget/widget-snapshot.json` are the snapshots the app and the widget saved.
  They hold numbers only, never message text.

Proof standards:

- Drive the path a person takes: open the app, tap, swipe, long-press. No launch arguments, test hooks or setters. The
  app fetches from the real hub over the tailnet.
- Keep the action and the state it leads to. Each journey keeps a screenshot and the accessibility tree of each state.
- Check the side effect, not only the screen. The plate's day and each tool's line must match the snapshot the app
  saved (`plate/checks.txt`). The widget must have saved its own snapshot during the journey and returned views every
  time WidgetKit asked (`home-widget/checks.txt`).
- Look at every screenshot you cite. The checks prove text and files; only the screenshot shows that the bloom drew.
- A failing journey is a finding. Report it with `result.txt` and the screenshot, and never loosen the journey to pass.

## Cleanup

```bash
.claude/skills/verify-tulipa/scripts/tulipa.sh cleanup
```

It shuts down and deletes only the run's simulator, found by the UDID that launch recorded and only when it's named
`Tulipa Verify`. Then it clears the run's state and prints the evidence folder, which it keeps. It never touches another
simulator, the iPhone or the hub. `.build/verify-tulipa` stays as the build cache. Run cleanup after every run, failed
ones too.

## One run per checkout

A run's state lives in `.build/verify-tulipa/run/`, and launch refuses while a run is up. Two worktrees can run at once:
each gets its own simulator and build folder, and both only read the hub.

## Other surfaces

This skill drives the iOS app and the Home Screen widget. Elsewhere:

- The widget's timeline rules: `verify-rhythm-widget`.
- Every widget size and look as views, without a simulator: `.build/release/contact-sheet`.
- The Mac menu bar app (LedgerMac) and the `ledger` CLI: CLAUDE.md's Commands.
- The real iPhone: `scripts/reinstall.sh`, only with Juan's OK.

## Gotchas

- Build signed. The script's build signs to run locally with `Config.local.xcconfig`'s team, and simulators need no
  profile. Built with `CODE_SIGNING_ALLOWED=NO`, as CLAUDE.md's compile check is, the app runs but the widget
  extension returns no views (`CHSErrorDomain Code=1101` in the simulator's log), and a placed widget stays a blank
  white card.
- In the simulator, the widget extension saves its snapshot in the device's own `Library/Caches`, not in its
  PluginKitPlugin container, which stays empty. `widget_snapshot()` reads it there.
- A journey checks against the snapshot the app saved, not the hub's file. The hub publishes every 15 minutes, and a
  journey relaunches the app, so the hub can move on mid-run.
- `home-widget` adds a widget each time it runs. Run it once per launch.
- iOS 27.1's runtime has only the iPhone Duo. `simctl create` without a runtime picks the newest runtime that has the
  device type, iOS 27.0 here.

## Keeping it honest

Change the journeys and `features/` in the same PR as the app. `/pstack:maintain-verification-skill` brings the map
back in line with the app.
