------------------------- MODULE RhythmWidgetBefore -------------------------
EXTENDS Naturals

\* What the Rhythm widget drew before the fixes in #8, modeled from token-widget
\* at main 14b43d3: Provider in
\* Apps/Widget/RhythmWidget.swift, SnapshotFeed and RefreshPlan in Sources/RhythmKit.
\* Time moves in whole hours. The mini always has a fresh snapshot, so "the feed answers"
\* means the phone reaches it over the tailnet and gets a snapshot this build decodes.

VARIABLES
    feedAnswers, \* the request in SnapshotFeed.latest succeeds and decodes (SnapshotFeed.swift:28-30)
    cacheDay,    \* the day of the snapshot in SnapshotFeed.cacheFile, against the phone's date:
                 \* "none", "today" or "earlier" (SnapshotFeed.swift:15-22)
    cacheAge,    \* whole hours since that snapshot's asOf, capped at 2 (WidgetSnapshot.asOf)
    drawn,       \* what Provider draws: "placeholder", "snapshot" (the feed's or the cache's)
                 \* or "sample" (RhythmWidget.swift:22-23, 31)
    handAtNow,   \* the entry on screen has moved asOf, which places the hand, to the current hour
                 \* (RhythmWidget.swift:34-37)
    reloadDue,   \* iOS will ask Provider for a new timeline (RhythmWidget.swift:39)
    source,      \* where the drawn snapshot came from: "none", "feed" (SnapshotFeed.swift:32),
                 \* "cache" (SnapshotFeed.swift:35) or "sample" (RhythmWidget.swift:31)
    says         \* what the widget says about how current its numbers are: on main, always "nothing"

vars == <<feedAnswers, cacheDay, cacheAge, drawn, handAtNow, reloadDue, source, says>>

Init ==
    /\ feedAnswers \in BOOLEAN
    /\ cacheDay = "none"          \* a fresh install has no cache file
    /\ cacheAge = 0
    /\ drawn = "placeholder"      \* RhythmWidget.swift:22-23; iOS draws the placeholder redacted
    /\ handAtNow = FALSE
    /\ reloadDue = TRUE           \* iOS asks for the first timeline once the widget is added
    /\ source = "none"
    /\ says = "nothing"

\* iOS asks for a timeline and the mini answers: the snapshot replaces the cache and is drawn
\* with one entry per hour left in its day.
TimelineFromFeed ==
    /\ reloadDue                  \* RhythmWidget.swift:39
    /\ feedAnswers                \* SnapshotFeed.swift:28-30
    /\ cacheDay' = "today"        \* SnapshotFeed.swift:31
    /\ cacheAge' = 0
    /\ drawn' = "snapshot"        \* RhythmWidget.swift:31
    /\ handAtNow' = TRUE          \* RefreshPlan.swift:20-22, RhythmWidget.swift:36
    /\ reloadDue' = FALSE
    /\ source' = "feed"
    /\ UNCHANGED <<feedAnswers, says>>

\* The mini doesn't answer, so the cache is drawn. Each entry moves asOf to its own hour, and when
\* the cache's day has ended, RefreshPlan gives one entry at the current hour.
TimelineFromCache ==
    /\ reloadDue                  \* RhythmWidget.swift:39
    /\ ~feedAnswers               \* SnapshotFeed.swift:28-30
    /\ cacheDay # "none"          \* SnapshotFeed.swift:20-21, 35
    /\ drawn' = "snapshot"        \* RhythmWidget.swift:31
    /\ handAtNow' = TRUE          \* RhythmWidget.swift:36, RefreshPlan.swift:21-22
    /\ reloadDue' = FALSE
    /\ source' = "cache"
    /\ UNCHANGED <<feedAnswers, cacheDay, cacheAge, says>>

\* The mini doesn't answer and there is no cache, so the invented week is drawn.
TimelineNothingSaved ==
    /\ reloadDue                  \* RhythmWidget.swift:39
    /\ ~feedAnswers               \* SnapshotFeed.swift:28-30
    /\ cacheDay = "none"          \* SnapshotFeed.swift:20, 35
    /\ drawn' = "sample"          \* RhythmWidget.swift:31 (?? .sample)
    /\ handAtNow' = TRUE          \* RefreshPlan.swift:22, RhythmWidget.swift:36
    /\ reloadDue' = FALSE
    /\ source' = "sample"
    /\ UNCHANGED <<feedAnswers, cacheDay, cacheAge, says>>

\* An hour passes within the day. A timeline for today's snapshot has an entry for this hour, so
\* its hand moves on; a timeline for an ended day has only the entry it was drawn with.
\* iOS's next timeline comes due (RefreshPlan.interval is 30 minutes).
NextHour ==
    /\ cacheAge' = IF cacheAge < 2 THEN cacheAge + 1 ELSE 2
    /\ handAtNow' = (drawn = "snapshot" /\ cacheDay = "today")   \* RefreshPlan.swift:21-22
    /\ reloadDue' = TRUE          \* RefreshPlan.swift:23
    /\ UNCHANGED <<feedAnswers, cacheDay, drawn, source, says>>

\* Midnight. The snapshot the phone holds becomes another day's. Its timeline's entries ended
\* with its day, so the last one, at 11 PM, stays on screen until iOS asks again.
Midnight ==
    /\ cacheDay' = IF cacheDay = "today" THEN "earlier" ELSE cacheDay
    /\ cacheAge' = IF cacheAge < 2 THEN cacheAge + 1 ELSE 2
    /\ handAtNow' = FALSE         \* RefreshPlan.swift:21
    /\ reloadDue' = TRUE          \* RefreshPlan.swift:23
    /\ UNCHANGED <<feedAnswers, drawn, source, says>>

\* You take the phone off the tailnet: Tailscale off, or no network.
LeaveTailnet ==
    /\ feedAnswers
    /\ feedAnswers' = FALSE
    /\ UNCHANGED <<cacheDay, cacheAge, drawn, handAtNow, reloadDue, source, says>>

\* You're back on the tailnet.
JoinTailnet ==
    /\ ~feedAnswers
    /\ feedAnswers' = TRUE
    /\ UNCHANGED <<cacheDay, cacheAge, drawn, handAtNow, reloadDue, source, says>>

Next ==
    \/ TimelineFromFeed \/ TimelineFromCache \/ TimelineNothingSaved
    \/ NextHour \/ Midnight
    \/ LeaveTailnet \/ JoinTailnet

Spec == Init /\ [][Next]_vars

\* Juan, Oct 30: "The widget never draws the invented sample week as your numbers."
NoInventedWeek == drawn # "sample"

\* Juan, Oct 30: "The widget never shows another day's numbers as today's."
NoOtherDayAsToday == (drawn = "snapshot" /\ handAtNow) => cacheDay = "today"

\* Juan, Oct 30: "Hours after the widget's last numbers never look quiet."
\* The hand on the current hour with numbers that end two or more hours earlier draws the hours
\* between as empty petals.
NoFakeQuietHours == (drawn = "snapshot" /\ handAtNow /\ cacheDay = "today") => cacheAge < 2

=============================================================================
