# CLAUDE.md

Build notes for agents working on Token Widget: an iOS widget that shows Juan's Claude and Codex usage, built from the
raw logs on each Mac.

## Workflow

Each change is one issue and one pull request against `main`. Leave the hub's checkout on `main`: the iPhone reinstall
job builds whatever is checked out.

## Layout

- `Sources/TokenLedger`: the shared core (rows, merge, file format, summary, meter samples, `WidgetSnapshot`). Builds for
  iOS and macOS.
- `Sources/LedgerCollector`: macOS only. Reads Claude Code, Claude Desktop and Codex logs (plain and zstd rollouts), and
  each tool's plan windows from the tool itself (`Limits`), kept in the hub's own history (`MeterHistory`).
- `Sources/RhythmKit`: the Rhythm widget's SwiftUI views and the snapshot feed.
- `Sources/ledger`, `Sources/contact-sheet`: the CLI and the renderer.
- `Apps/`: the iOS app, the widget extension, the Mac menu bar app and the app's UI journeys (`Apps/iOSUITests`, the
  `TulipaUITests` target), generated into `TokenWidget.xcodeproj` by xcodegen from `project.yml`.
- `.claude/skills/verify-tulipa`: drives Tulipa and its Home Screen widget on a simulator of its own and keeps the proof
  in `shots/verify-tulipa/`. Its `features/` maps what each journey proves.

## Design

The app is called Tulipa, the tulip's botanical name. A tulip opens with the day and closes at night, and its
flower is built in threes, like the three tools and the three-petal icon. Tulipa is every name the phone shows: the
app's and the widget extension's `CFBundleDisplayName`, the widget's `configurationDisplayName` and its intent's title,
and the app's own title. The code (`RhythmKit`, the `Rhythm*` views), the Figma components and the widget kinds
(`Rhythm`, `RhythmUsageLeft`, `RhythmWeek`) keep the name Rhythm. Never change a kind: iOS drops every widget already
placed under the old one.

The widgets and the app icon are drawn in Figma first, in the Rhythm file.
`RhythmPalette` and `RhythmType` hold its Rhythm Color variables and text styles, mode by mode, and the bloom's geometry
is its 150-point component scaled. Change a value in both places. In Figma a fill bound to a color variable takes its
opacity from the variable inside instances, so strengths (the heat levels) sit on layer opacity there.

The Figma file always keeps what shipped apart from what didn't (Juan, Oct 31):
- **Shipped:** the pages after `——— Shipped ———` (Widgets, App, App Icon, Components, Foundations) match `main`. Each
  board carries a green `Status · Shipped` tag naming the commit.
- **Options:** drawn only on Explorations, each board named `Exploration · …` and tagged with its issue and outcome.
- **Retired:** work that stopped shipping moves to Archive as `Archived · …`.
- **When something ships:** its final frames go on the shipped page, and the tags follow.

The second Lock Screen widget, Usage Left, is Figma's Rhythm Usage Left (layout A, bars; `RhythmUsageLeft`): each
tool's weekly window as the % left and the day it resets, from the hub's readings, with the tool's mark beside
its name. A tool at 0% says when it's back ("back Wed 8:02 AM", only the day at a large text size), and the title says
when the numbers are from once they're more than an hour old. Its columns are as wide as their widest text, and the bars
take what's left.

Each tool's mark is its maker's own file, kept in `docs/marks` with where it came from: Claude's Spark,
OpenAI's Blossom for Codex (OpenAI has no Codex mark) and Grok's logomark. `ToolMark` draws the files' path data as they
are, scaled to each outline's own bounds, in the files' colors (Clay, black or white; Figma's `mark/*` variables) and in
the one ink where iOS tints the widget. Never recolor or edit a mark, and never use one in Rhythm's own branding: the
app icon stays the three petals. The marks show beside each tool's line: in the Usage Left rows, the medium and large
widgets' tool lines and the app's plate. Grok's tools report no tokens, so its hours draw only as the bloom's leaves,
from the hub's limit readings, which start Oct 30, 8:33 PM.

The app icon ships as an Icon Composer file, `Apps/iOS/AppIcon.icon`, not PNGs: a solid background and one group per
petal, Claude in front. It is the dark icon in every appearance (Juan's ask): Default takes Dark's near-black
background and petal colors. iOS adds the glass, masks the corners and builds Clear and Tinted from each petal's Mono
strength; a flat icon set gets neither the layered glass nor a Clear look of its own. `contact-sheet app-icon` writes
the file from `AppIcon.petals`, the Figma master's numbers, and `scripts/icon-check.sh` renders every appearance and
size with Icon Composer's own renderer. Check those renders against Apple's icon rules before an icon change ships: one
centered glyph inside the center 80%, no words, nothing too thin to read at 29 pt, and a mark that still reads in one
color.

Tokens are all four counts a response reports: fresh input, output, cache writes and cache reads. The bloom is in
Nocturne, the app's plate palette (Figma's Bloom, Style=Nocturne; Juan's pick), so the app and the widgets
look like one thing. The still life before it is on Figma's Archive page.
- **Petals:** each tool's hour is a needle-tipped tepal whose tip lands exactly on its value, washed from a deeper base
  to the tool's true color: Claude's and Codex's tokens on the month's scale. Its belly is about the slot's width
  halfway up (fuller at Juan's ask) and 1.11 of it at its widest, so fanned petals keep their gap. Grok,
  its rise in its weekly limit on its own scale (`grokFullPetal`: the 90th-percentile hour of its last seven days, at
  least 1%), is a leaf, since it's a different unit.
- **Fanning:** tools that share an hour fan across its slot, Claude, Codex and Grok clockwise, and a lone tool keeps the
  whole slot.
- **Layers:** the six days before are translucent layers under today's petals (the Double bloom, Juan's pick), so the
  hours kept day after day come out deeper, like a double tulip's inner petals. Each is a
  `DaySilhouette`: an outline through each hour's length, smoothed on the radius and kept between where the petals start
  and the rim, with the middle cut out (even-odd) so the total sits on clean ground. Each is the ink at 5%, Juan's cap,
  so all six together reach about 26% on a heavy week, and tinted keeps that opacity of its one ink.
- **Ground:** flat, a petal blush in light and Queen of Night plum in dark, with no gradient and no blotch, so the petals
  are the only mass of color. Only the app's plate draws the month's typical day, as a 0.75-point pencil line in the ink
  beside the layers (`Bloom`'s `pencil`; Juan's pick). In the widgets the layers say the same from the real
  week.
- **Caption:** a plate caption in Geist Serif names the numbers' day ("31 October") in the small widget's bottom-left
  corner, where those hours draw, only on a day with nothing between midnight and 6 AM. The medium and large write the
  day out over their lines.
- **Hours:** noon sits at the top (Juan's pick from four drafts), so the day's petals open upward like a tulip
  in daylight: 6p at the right, midnight at the bottom, 6a at the left. The dial names those four hours where its ticks
  were, in the heatmap axis's words; read as a clock face, an unnamed 24-hour dial put 9 PM where 10:45 sits. In the
  widgets the names sit inside the bloom's frame, so the dial gives up about a tenth of its size (`HourNames.within`).
  On the plate they sit around the bloom, which keeps its size, and a straight 24-hour line under it (`DayLine`) gives
  the exact hours.

The medium and large are the app's plate in miniature (as Figma's `Exploration · Double bloom` draws
them). The medium has the bloom at left and, at right, the numbers' day ("Saturday, 31 October", Geist Serif), the share
line ("all Claude · busiest 9 PM") and one line per tool (`ToolLines`, from `UsageRow.rows` like Usage Left): its mark,
name, week-left bar, % and reset day, or when it's back. The large has the bloom centered, then the day, the share line
with the week's total ("· 10B this week") and the tool lines as a centered block. A status (a reinstall reminder,
another day's or old numbers, a silent Mac) takes the share line's place, as it took the heatmap's title before. Where
the lines don't fit, as at xLarge on a smaller iPhone, they drop the bar, then the time a tool is back. The 7-day
heatmap, the daily columns and the tool key left the widgets with the Double bloom.

The Week widget (kind `RhythmWeek`, display name Week; Juan's pick) brings the heatmap he liked back
as a kind of its own, in the Double bloom's logic with hard edges. Each of the seven days is a row of 24 hour cells,
oldest first (`WeekGrid`). The six days before are the ink at half their heat strength (`RhythmPalette.past`), as the
bloom's layers are the ink. Today's row, a little apart, is in its tools' colors and stops at the hour shown, where the
bloom's dot is (`hoursDrawn`), so the hours after the last numbers draw nothing rather than look quiet.
- **Home Screen:** the small is the week's total over the grid. The medium puts today's bloom beside the week's days,
  its total and the grid with each day's initial. The large stacks today (the bloom, the day, the share line and the
  tool lines) over the week.
- **Lock Screen:** the rectangle is the week's total over the grid, today's row the brightest. The circle is growth
  rings (`GrowthRings`): each day a ring of hour cells on the bloom's dial, the oldest inside and today outside, 1.7
  times as deep, run to the circle's edge so the middle holds today's total, or the numbers' weekday when they're
  another day's.
- **Status:** a status goes under the small's total and the medium's days, takes the share line's place in the large
  and the title's in the rectangle. The circle has room for none of them.
- **Tool names:** like Tulipa's small, the Week's small and medium name no tool in sight; VoiceOver hears the share.

The Lock Screen's strip, the plate's 24-hour line and the Week widget's today give each hour to whichever of Claude and
Codex wrote more. Wherever the colors appear, something names the tools: the medium's and large's share and tool lines,
the Lock Screen's line ("all Claude · busiest 4 PM") and the plate's lines. The bloom's middle reads just the total and
"tokens" (at Juan's ask), so the small widget names no tool in sight; VoiceOver still hears the share there. On
both grounds each tool's full color stands 3:1 off the ground and each heat level sits apart from the next
(`PaletteTests`), which is why Claude's petals and cells deepen to #C4623F on blush, where #D97757 reached only 2.6:1;
its mark keeps its Clay. Tinted and clear draw no ground or washes, just one ink at 100%, 70% and 45% for Claude, Codex
and Grok.

The widgets follow Apple's legibility guidance:
- **Text** is 11 points or more, and never shrinks below that to fit.
- **Dynamic Type:** each Rhythm text style follows an iOS text style and grows with the person's text size up to xLarge,
  the largest size every layout holds. `RhythmType` keeps Apple's Dynamic Type sizes itself, because on a Mac, where the
  contact sheet draws, text styles have the Mac's sizes and don't grow.
- **Margins** are the system's (`widgetContentMargins`, handed to the views as `rhythmMargins`): 16 points on the iPhone
  Home Screen (Figma's space/widget). The small widget's bloom, a graphic, keeps Apple's tighter 11 (space/graphic).
- **Lock Screen:** colors are opaque grays (Figma's Vibrant mode), not white at an opacity: there a pixel's opacity sets
  how much wallpaper shows and its brightness how vibrant it reads. The app and the contact sheet stand in for the
  system's material with `vibrantPreview(onLight:)`.

The app is one plate of today (Juan's pick from round 2, Nocturne, on Figma's Explorations page). It sits on a
flat ground, Queen of Night plum in dark and a petal blush in light; Juan didn't want the still life's gradient on a
whole screen. The bloom is the widget's, large, with its layers and the month's pencil line, and the 24-hour line under
it. Under it, the numbers' day in plain words ("Saturday, 31 October"; Juan's pick, which dropped *Tulipa*
with a cultivar and the plate number), one line per tool from the Usage Left readings with the weekdays spelled out, the
three in a block centered under the rule with every line starting at the same edge, and when the numbers were
last updated, the snapshot's own time, not the moment the plate is drawn: saved ones when the phone can't reach the
mini, and any Mac silent since the day began. "Widgets" opens a sheet of the widgets one at a time, each with how to add
it. `PlateLook` takes its colors from `RhythmLook`, one palette for the app and the widgets, and keeps only the
sheet's own; `PlateType` holds Figma's Tulipa/* text styles. `contact-sheet plate` renders it, light, dark, saved and
waiting, with the sheet's pages.

Tulipa uses two type families (Juan, Oct 31): Geist Serif for the plate's words, the bloom's total and the
widgets' caption and day, and SF Pro Rounded for every small word, the widgets' included. Geist Serif is Vercel's
(v1.9.0, OFL-1.1). The app and the widget extension each bundle `Apps/Fonts/GeistSerif-Regular.ttf` with its `OFL.txt`
(`UIAppFonts` in `project.yml`), since iOS doesn't ship it, and `FontTests` checks the file's name against
`PlateType.serif`, because a wrong name falls back to SF Pro without a word. The contact sheet registers the same file,
so its renders don't depend on the Mac's fonts. It has one weight and no italic, so the genus, the notes and the caption
stand upright. Figma's font library doesn't carry Geist Serif yet, so the Figma file sets Source Serif 4 in its place
(Juan: "Keep the stand-in"); switch the Tulipa/* and Rhythm/Total/* styles once it does.

## Machines

The mini is the hub (`scripts/hub.sh`). Every 15 minutes it fetches each other Mac's ledger, collects its own, and
publishes the day's snapshot, which the phone fetches over the tailnet. Each other Mac collects its own ledger and
serves it on the tailnet (`scripts/feed.sh`, set up from the mini over SSH). Its URL lives in the hub's `feeds.json`,
outside git. A fetched ledger replaces the last copy only when every row parses and belongs to that Mac. The copy's
modification time is when that Mac collected it, and the snapshot reports it as that Mac's last report.

Both collect only the logs touched in the last 35 days (`--days 35`; the widget reads 30), and cache what each log
yields, keyed by its size and modification time (`--cache`). So a run re-reads only what changed: a log can't hold a
response newer than its last change, and archived rollouts never change.

## Commands

```bash
swift test                                                       # all tests
scripts/verify-widget.sh                                         # the widget against Juan's three rules: TLC on docs/statechart, then every step through RhythmKit
swift build -c release                                           # the CLI and the renderer
.build/release/ledger collect --machine mini                     # this Mac's ledger -> data/ledger-mini.jsonl
.build/release/ledger collect --machine mini --days 35 --cache data/cache.json   # only recent logs, unchanged ones from the cache
.build/release/ledger summary data/ledger-mini.jsonl --tz America/Los_Angeles
.build/release/ledger limits                                     # each tool's plan windows, read from the tool now
.build/release/ledger fixtures                                   # real days (today, busiest, typical, quiet, a limit, a silent Mac, most Codex) -> data/fixtures
.build/release/contact-sheet                                     # every size and look -> shots/contact-sheet*.png
.build/release/contact-sheet app-icon                            # the app icon from AppIcon.petals -> Apps/iOS/AppIcon.icon
scripts/icon-check.sh                                            # Icon Composer's renders of every appearance and size -> shots/icon-*.png
xcodegen generate                                                # after project.yml changes
xcodebuild -project TokenWidget.xcodeproj -scheme TokenWidget -destination 'generic/platform=iOS Simulator' -derivedDataPath .build/xcode CODE_SIGNING_ALLOWED=NO build
xcodebuild -project TokenWidget.xcodeproj -scheme LedgerMac -destination 'platform=macOS' -derivedDataPath .build/xcode build
scripts/hub.sh install                                           # the mini's hub: publish every 15 min, served on the tailnet
scripts/hub.sh status                                            # its jobs, the serve path (host masked), the snapshot's and each ledger's age
scripts/hub.sh uninstall                                         # removes the jobs and the serve path, keeps the data
scripts/feed.sh deploy                                           # from the mini: the MacBook collects every 15 min and serves its ledger on the tailnet
scripts/feed.sh status                                           # its jobs and serve paths (host masked), and its ledger as the mini fetches it
scripts/feed.sh uninstall                                        # removes its jobs and serve path and the mini's feed, keeps the data
scripts/reinstall.sh status                                      # the last install and when its free profile expires
scripts/reinstall.sh run --force                                 # rebuild signed and reinstall on the iPhone now
scripts/reinstall.sh install-job                                 # every 3 hours; acts only in the profile's last 2 days
.claude/skills/verify-tulipa/scripts/tulipa.sh launch            # Tulipa on a new headless simulator, built signed from this checkout
.claude/skills/verify-tulipa/scripts/tulipa.sh doctor            # is that run worth driving: device, build, hub, the app's copy
.claude/skills/verify-tulipa/scripts/tulipa.sh journey plate     # or widgets, home-widget: a user journey, its proof in shots/verify-tulipa/<time>/
.claude/skills/verify-tulipa/scripts/tulipa.sh cleanup           # deletes that simulator, keeps the proof
```

## Data

Real usage stays out of git: `data/`, `shots/` and `decisions.tsv` are ignored. Only numbers are ever
kept from the logs, never message text. Only previews and the widget placeholder use `WidgetSnapshot.sample`, an invented
week; with no snapshot it can read, the widget says it's waiting for the Mac mini.

## Rules that came from mistakes

- Dedupe Claude by `message.id` and Codex by `response_id`, across every file and machine. Each content block repeats
  its response's usage, and resumed sessions copy history.
- Codex rollouts can be zstd-compressed (`.jsonl.zst`), and Claude Desktop keeps most of its logs under hidden folders.
  Count with tools that see both before trusting a number.
- Times are written to the exact millisecond through `Timestamp.format`; the ISO 8601 style truncates.
- Plan meters are account-wide and sampled with gaps: never add them, and treat daily peaks as lower bounds.
- Read plan windows from each tool, never from another app's copy: Claude's from Anthropic's usage endpoint with Claude
  Code's Keychain sign-in (read per request, never stored or printed), Codex's from the `rate_limits` its session logs
  record each turn, Grok's from the Grok CLI's `_x.ai/billing` over `grok agent stdio`. The method needs its underscore:
  plain `x.ai/billing` answers "Method not found". Grok's tools keep no token counts, so Grok shows as its weekly limit.
- Only weekly windows are read and shown. Juan asked to drop Claude's 5-hour window on Oct 30, so it
  and its warning are gone.
- The widget draws only numbers it has (found by a statechart of what it shows). Each moment of
  its timeline judges the snapshot afresh (`Freshness`): today's numbers at most an hour old move the dot on to now,
  older ones keep it at their time and say "As of 2:10 PM", and another day's say "Yesterday's numbers", including at the
  midnight moment `RefreshPlan` adds. Moving the dot to every entry's hour drew hours without numbers as quiet and put
  yesterday's bloom on today's clock. In Figma each widget component has them as State variants (Current, Old, Other day,
  Waiting), shown in use on the Widgets page's "States / Numbers not current" board. `scripts/verify-widget.sh` checks
  the rules on every ordering of refreshes, hours, midnight and the tailnet, through the real code. Run it on
  any change to the widget's timeline, refresh, feed or freshness code: `.claude/skills/verify-rhythm-widget` says how.
- Some Codex rollouts have no `token_usage_record` at all: Codex Desktop before about September 2026, and older `codex
  exec`, SDK and TUI runs. Count each rise in their running totals once, keyed by session and the total reached. The
  first event counts only its own last turn, so a resumed session never counts its history twice.
- Bump `CollectorCache.currentVersion` whenever parsing changes what a log yields, or cached logs keep the old reading.
- Spawn per file inside its own autorelease pool. A command-line tool never drains the outer one, and the MacBook's
  first collection ran out of file descriptors after about 250 compressed rollouts.
- The widget's timeline asks for its next refresh 30 minutes out (`RefreshPlan`). Asking only after its last hourly
  entry held the day's first snapshot until midnight.
- A Mac's last report is when it collected its ledger, not its last response. Counting the last response made an awake
  but idle MacBook read as "hasn't reported", which hides the day's amount.
- The hub and the phone update separately. When the snapshot's keys change, have the hub keep writing the keys the
  installed build reads beside the new ones, install the hub (`scripts/hub.sh install`) before the phone, and drop the
  old keys only once the phone and `main` both have the new build: the reinstall job builds `main`. A widget that can't
  decode the snapshot keeps its saved copy, which reads as old after an hour, and with none it waits for the Mac mini.
- Xcode signs with its cached team profile for as long as that's valid, so a reinstall inside the profile's last 2 days
  kept the old expiry and renewed nothing. `scripts/reinstall.sh` sets the app's and the widget's cached
  profiles aside before it builds, so Xcode fetches fresh ones good for 7 days, puts them back if the build fails, and
  says so if a reinstall doesn't move the expiry later.
- A widget must be built signed to draw in the simulator. Built with `CODE_SIGNING_ALLOWED=NO`, as the compile
  check above is, the app runs but the extension returns no views (`CHSErrorDomain Code=1101` in the simulator's log),
  and a placed widget stays a blank white card. Signing to run locally, as `tulipa.sh` builds, needs no profile.
