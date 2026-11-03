# Rhythm widget statechart

A TLA+ model of what the Rhythm widget shows on the Home Screen, which TLC (the TLA+ model checker) holds to three
rules Juan agreed to on Oct 30, 2026:

1. `NoInventedWeek`: "The widget never draws the invented sample week as your numbers."
2. `NoOtherDayAsToday`: "The widget never shows another day's numbers as today's."
3. `NoFakeQuietHours`: "Hours after the widget's last numbers never look quiet."

- `RhythmWidget.tla` models the code on `main` at 9891556, and was confirmed against 84fdf3d, 5923127,
  1886cf0, bb56328, 247ff65, a95e42b, 3b0b256 and 20f1080, whose lines it cites. It covers `Provider` in `Apps/Widget/RhythmWidget.swift`, and `RhythmTimeline`,
  `RefreshPlan`, `SnapshotFeed` and `Freshness` in `Sources/RhythmKit`. Every condition cites the file and line it comes
  from. All three rules hold.
- `RhythmWidgetBefore.tla` models the code before #8 (14b43d3). TLC found four ways it broke the rules, all fixed in #8.
- `RhythmWidget.graph.json` is TLC's state graph of `RhythmWidget.tla`: every state it can reach, and every step
  between them. `RhythmModelReplayTests` takes every step through RhythmKit's real code, and checks that the code shows
  the state the model says and keeps the rules.
- `RhythmWidget.map.mjs` labels each state and step in the words of what's on screen, for the chart.

## Check it

```bash
scripts/verify-widget.sh
```

From the repo's root, this runs TLC on both models with pinned versions of TLC and Java. It checks that the graph is the
one TLC finds, then runs the replay. `--mutants` also breaks the code three ways in a copy, and checks that the replay
catches each break. `.claude/skills/verify-rhythm-widget/SKILL.md` covers when to run it, what it covers, and how to
read a failure.

## Draw it

TLC needs Java 11 or later and `tla2tools.jar` from the TLA+ releases on GitHub. Charts come from pstack's `statechart`
skill. From this folder:

```bash
export TLA2TOOLS=/path/to/tla2tools.jar JAVA=/path/to/bin/java
node <pstack>/skills/statechart/scripts/statechart.mjs from-spec RhythmWidgetBefore.tla --fixed RhythmWidget.tla \
  --label "the fix" --map RhythmWidget.map.mjs --title "Rhythm widget on the Home Screen" \
  --expect-broken NoInventedWeek,NoOtherDayAsToday,NoFakeQuietHours --out ../../.build/statechart --png
```

It exits 0 while the old model breaks exactly those three rules and today's breaks none. It writes the charts and
`stories.md` into `.build/statechart`, which git ignores.

## Keep it true

When the widget's timeline, refresh plan, feed or freshness code changes, update `RhythmWidget.tla` to match the code
and fix its cited lines. Then rerun the check with `--update-graph`, and read the graph's diff. The skill's coverage
record holds the commit the model was last confirmed against.

The model leaves out:

- The mini going quiet, and "hasn't reported" for a silent Mac.
- A snapshot the build can't read, which it treats as none.
- The reinstall reminder.
- The gallery preview.
- Gaps under an hour.
- Differences between widget sizes.
- The Usage Left widget.
- The hour of the day. So the model lets midnight pass twice within an hour, which no clock does. TLC checks those 4
  steps, and the replay skips them.
