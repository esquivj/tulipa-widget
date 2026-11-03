---
name: verify-rhythm-widget
description: Check a change to the Rhythm widget against Juan's three rules (it never draws the invented sample week, never shows another day's numbers as today's, and never makes the hours after its last numbers look quiet). Use before opening or merging a PR that touches RhythmTimeline, RefreshPlan, SnapshotFeed, freshness/shown/status in RhythmViews.swift, the widget's Provider or entry view, docs/statechart, or the replay test, or that changes when the widget refreshes, what it keeps, or what it says at midnight or once its numbers are old.
---

# Verify the Rhythm widget

The Home Screen widget promises to draw only numbers the phone has and to say how old they are. Juan agreed to three
rules for it on Oct 30, 2026:

| Rule | Juan's sentence | What breaking it costs |
| --- | --- | --- |
| `NoInventedWeek` | "The widget never draws the invented sample week as your numbers." | Made-up usage reads as his. |
| `NoOtherDayAsToday` | "The widget never shows another day's numbers as today's." | Yesterday's bloom sits on today's clock as today's use. |
| `NoFakeQuietHours` | "Hours after the widget's last numbers never look quiet." | Hours the phone has no numbers for look like hours without use. |

Every one of these broke before #8, each only after an ordering that tests didn't try:
midnight off the tailnet, or two hours without a refresh. Tests rarely reach those orderings, so the check covers all of
them:

1. **TLC** (the TLA+ model checker) explores every ordering of refreshes, hours, midnight and the tailnet in
   `docs/statechart/RhythmWidget.tla`, and checks the rules in every state. It also checks that
   `RhythmWidgetBefore.tla`, the code before #8, still breaks all three, which proves the rules can fail.
2. **The replay** (`Tests/RhythmKitTests/RhythmModelReplayTests.swift`) takes every step of TLC's state graph
   (`docs/statechart/RhythmWidget.graph.json`) through the real RhythmKit code. After each step, it checks that the code
   shows the state the model says and that the rules hold on what the code shows. That ties the model to the code: a
   code change that breaks a rule fails here, and so does a model that has drifted from the code.

No verifier runs on Swift, so the replay checks the code by running it on every step the model allows. Plain
`swift test` runs it too.

## Does your change touch it?

```bash
git diff --stat 20f1080 -- Sources/RhythmKit/RhythmTimeline.swift Sources/RhythmKit/RefreshPlan.swift Sources/RhythmKit/SnapshotFeed.swift Sources/RhythmKit/RhythmViews.swift Sources/RhythmKit/Bloom.swift Apps/Widget/RhythmWidget.swift Sources/TokenLedger/WidgetSnapshot.swift Sources/TokenLedger/Summary.swift
```

`20f1080` is the sync commit (see the coverage record below). If the command lists a file, run the check, then confirm
that the coverage record still describes that file. Also run the check after any change to `docs/statechart`, the replay
test, `scripts/verify-widget.sh` or `scripts/tlc-graph.swift`.

## Run it

```bash
scripts/verify-widget.sh
```

It takes about 6 seconds once the package is built, and a fresh checkout's first build adds about 20. TLC needs under a
second per model, and the replay a quarter of a second. A pass prints four lines and exits 0:

```
TLC: RhythmWidget.tla keeps NoFakeQuietHours NoInventedWeek NoOtherDayAsToday in all 38 states it can reach.
TLC: RhythmWidgetBefore.tla, the code before #8, breaks NoFakeQuietHours NoInventedWeek NoOtherDayAsToday, as it should.
Swift: Replayed 132 of the model's 136 steps through RhythmKit (680 steps in all), reaching all 38 states; the other 4 pass midnight twice in an hour, which no clock does.
verify-widget: the widget keeps Juan's three rules.
```

TLC v1.7.4 and Temurin Java 21.0.13+9 are pinned by sha256 and kept in `~/Library/Caches/TokenWidget/verify-tools`.
If the script says one isn't there, ask Juan before you rerun with `--fetch`. That downloads `tla2tools.jar` (2.3 MB)
from github.com/tlaplus and the Java runtime for Apple silicon (48 MB) from github.com/adoptium, and checks each against
its pinned sha256. `TLA2TOOLS` and `JAVA` point the script at other copies instead.

`scripts/verify-widget.sh --mutants` also breaks the code three ways in a copy under `.build/verify/mutants`, and fails
unless the replay catches each break by the rule it breaks. It takes about 30 seconds more. Run it whenever you change
the replay, the script, or a line a mutant patches:

| Mutant | File | The break | Rule it must trip |
| --- | --- | --- | --- |
| The timeline falls back to the invented week | `RhythmTimeline.swift:24` | `?? .sample` after `SnapshotFeed.latest(...)` | `NoInventedWeek` |
| Freshness forgets other days | `RhythmViews.swift:334` | `if false, date < today {` | `NoOtherDayAsToday` |
| Numbers stay current for three hours | `RhythmViews.swift:339` | `> 3 * 3600` for `> 3600` | `NoFakeQuietHours` |

## When it fails: a bug in the code, or a model to update

The failing line says which part failed.

1. **"TLC finds RhythmWidget.tla breaking a rule"**: the model allows an ordering that breaks a rule, and TLC prints
   that ordering as states ("The behavior up to this point is"). If you changed the model to describe a code change,
   that code change is a real bug. Tell Juan about it, in his words, with the ordering. Never weaken, drop or rename a
   rule to make the check pass: the rules are Juan's.
2. **"RhythmWidgetBefore.tla should break exactly ..."**: the old-code model stopped breaking a rule, or the rules in
   `RhythmWidget.cfg` changed. `RhythmWidgetBefore.tla` describes the code at 14b43d3, so leave it alone. Add a rule
   only with Juan's sentence and a model of code that breaks it.
3. **"TLC's state graph isn't the committed one"**: the model changed after the graph was written. If you meant to
   change it, run `scripts/verify-widget.sh --update-graph`, read the diff of `RhythmWidget.graph.json` (one line per
   state or step), and commit the model and the graph together.
4. **The replay names a rule** ("NoFakeQuietHours: ... The code breaks it in 26 runs. The shortest: ..."): the real
   code, taken through steps the model allows, broke the rule. The story gives the steps, with the clock after each,
   then what the code shows and what the model says. This is a real bug, unless the story is something no phone can do.
   Report it to Juan with the story, and don't change product code unless he asks.
5. **The replay says "The code shows something the model doesn't"** and names no rule: the code and the model disagree
   on a variable. Compare the two lines at the end of the story.
   - The change was meant to do this (say, a new refresh interval): the model is out of date. Update it as described
     below.
   - The change wasn't meant to do this: it's a bug in the code. Something changed that nobody agreed to.
   - The code does what Juan agreed (`docs/statechart/README.md`, CLAUDE.md's "Rules that came from mistakes") and the
     model doesn't: the model was wrong. Fix it, and say so in the PR.
6. **"No real clock reaches these steps"** or **"The replay never reaches these states"**: the model changed so that the
   replay can't drive some step or state on a clock. Either the model allows something impossible, or `ReplayPlan`'s
   clock needs a new rule. Today's one exemption is midnight passing twice within an hour. If you add another, put its
   reason in the test and in the README's list of what the model leaves out.
7. **"The model has a step the replay can't take"** or **"The model's variables are ..."**: the model gained an action
   or a variable. Map it in `ReplayPhone.take` or `ReplayPhone.observed`, citing the code line it comes from.

To settle doubt about a story, rebuild it as a plain test the way `RhythmTimelineTests` does. Load the timeline at the
story's times through `RhythmTimeline.load`, then check what `shown(at:)` and `status` give. If the real code shows the
bad thing there, it's a bug. If the story can't be built, the model or the replay's mapping is wrong: fix that, never
the rule.

## How the replay reads the code

Each model step is one call, or one tick of the clock, in `ReplayPhone.take`:

| Model step | In the code |
| --- | --- |
| `TimelineFromFeed`, `TimelineFromCache`, `TimelineNothingSaved` | iOS asks for a timeline: `RhythmTimeline.load(now:from:cache:)`, as `Provider.timeline` does. On the tailnet the feed is a file holding the mini's snapshot, published three minutes earlier. Off it, the feed is `http://127.0.0.1:9`, where nothing listens. Which of the three steps happens is the code's choice. |
| `NextHour`, `Midnight` | The clock moves on an hour: within the day before 11 PM, and across midnight from the 11 PM hour. iOS then shows the timeline's last moment that has come, judged at its own date (`Entry.now`). |
| `LeaveTailnet`, `JoinTailnet` | The feed switches. |

After each step, `ReplayPhone.observed` reads the model's eight variables from what the code shows:

| Variable | Read from |
| --- | --- |
| `feedAnswers` | Whether the phone is on the tailnet. |
| `cacheDay`, `cacheAge` | The saved copy (`SnapshotFeed.cached`): its day against today's, and the hour marks since its `asOf`, two meaning two or more. |
| `drawn` | `placeholder` before the first refresh, `waiting` for a moment with no numbers, `snapshot` when the moment shown carries exactly the saved numbers, `sample` for `WidgetSnapshot.sample`. Anything else fails. |
| `handAtNow` | Whether `shown(at:)` reaches the moment shown, which puts the dot there. |
| `says` | `status(installExpires: nil, now:)`: `nothing`, `as of` (`.old`), or `yesterday` (`.otherDay`). |
| `reloadDue` | Whether the clock has passed the timeline's `reload`. |
| `source` | Whether the last refresh drew the feed's numbers, the saved ones, or none. |

The clock runs in Los Angeles. Each run starts at five past an hour on Oct 20, 2026. The longest run takes 29 steps and
ends at 12:05 AM on Oct 22, well clear of daylight saving's end on Nov 1. Refreshes happen at five past the hour.

## Changing the model when a change is intended

1. Edit `docs/statechart/RhythmWidget.tla` to match the new code, and cite the file and line on each condition you
   touch, as its comments do. Leave the three rules as Juan wrote them.
2. If the model gains an action or a variable, map it in `ReplayPhone.take` or `ReplayPhone.observed`.
3. Run `scripts/verify-widget.sh --update-graph`, and read the graph's diff.
4. Run `scripts/verify-widget.sh --mutants`. Update a mutant whose line moved: the script says which.
5. Update the line numbers in the coverage record and in `docs/statechart/README.md`.
6. Move the sync commit forward, but only after you've confirmed that the model, the replay's mapping and every line
   cited here describe the code at the new commit. Then commit all of it with the code change.

The charts come from pstack's `statechart` skill. Its command is in `docs/statechart/README.md`, and they're optional.

## Coverage record

**Sync commit: `20f1080`** (Nov 1, 2026: the Double bloom widgets, on the app's plate). At that
commit the model, the replay and the lines below describe the code.

| Code | Functions and lines at the sync commit | Checked by |
| --- | --- | --- |
| `Sources/RhythmKit/RhythmTimeline.swift` | `RhythmTimeline.init(snapshot:now:)` 16-20, `RhythmTimeline.load(now:from:cache:)` 23-25 | running it in the replay |
| `Sources/RhythmKit/RefreshPlan.swift` | `RefreshPlan.interval` 9, `RefreshPlan.init(snapshot:now:)` 17-30 | running it in the replay |
| `Sources/RhythmKit/SnapshotFeed.swift` | `cached(at:)` 19-22, `latest(from:cache:timeout:)` 25-36 | running it in the replay, with a file and a closed port in place of the tailnet URL (`url`, 10-13, isn't run) |
| `Sources/RhythmKit/RhythmViews.swift` | `freshness(at:)` 331-340, `shown(at:)` 353-358, `status(installExpires:now:)` 360-369 | running it in the replay |
| `Sources/RhythmKit/RhythmViews.swift` | `RhythmSmall`, `RhythmMedium`, `RhythmLarge` and `RhythmRectangular` draw `shown(at: now)` and `status(..., now: now)`: 29-30, 71-72, 127-128, 164-166 | reading |
| `Sources/RhythmKit/Bloom.swift` | the dot at `snapshot.nowHour`: 44 | reading |
| `Apps/Widget/RhythmWidget.swift` | `Provider.placeholder` 26-28; `Provider.timeline(for:in:)` 35-40, which makes each moment an entry judged at its own date; `RhythmEntryView.body` 59-77, which draws `RhythmWaiting` with no numbers | reading: the widget extension isn't in the Swift package |
| `Sources/TokenLedger/WidgetSnapshot.swift`, `Sources/TokenLedger/Summary.swift` | the snapshot's fields and coding, and `LocalClock` | the replay, through the code above |
| `docs/statechart/RhythmWidget.tla`, `RhythmWidgetBefore.tla` and their `.cfg` files | the model of the code, and of the code before #8 | TLC |

## What it doesn't cover

- **Usage Left** (`UsageLeftEntryView`, `RhythmUsageLeft`). Its title judges the same `freshness(at:)`, but nothing
  checks what it shows.
- **The Week widget** (`WeekEntryView`, `Sources/RhythmKit/Week.swift`). It draws the same `Provider`'s moments
  through the same `shown(at:)` and `status`, and ends today's row and ring at `nowHour`, the dot's hour
  (`hoursDrawn`). `WeekTests` checks that at current and old numbers; the replay doesn't run it.
- **Gaps under an hour.** Refreshes come at five past the hour, with numbers three minutes old, so numbers that cross an
  hour mark before the moment shown go old an hour sooner than the model says. That errs toward "As of", never toward a
  rule.
- **When iOS refreshes.** The model lets a refresh happen at any point after its reload is due, and never sooner.
- **Widget sizes and pixels.** The replay reads what the views draw from (`shown(at:)` and `status`), and the views are
  covered by reading.
- **The reinstall reminder, the gallery preview and `Provider.snapshot(for:in:)`.**
- **The mini going quiet, and a Mac that hasn't reported.** The feed always has fresh numbers when it answers.
- **A snapshot the build can't decode.** It reads as none.
- **Daylight saving and time zones other than Los Angeles.**
- **Midnight passing twice within an hour:** 4 of the model's 136 steps. TLC checks them, but the replay can't take them
  on a clock.
