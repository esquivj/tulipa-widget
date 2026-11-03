----------------------------- MODULE RhythmWidget -----------------------------
EXTENDS Naturals

\* What the Rhythm widget draws, modeled from token-widget at main 9891556 (lines cited as
\* of 20f1080): Provider in Apps/Widget/RhythmWidget.swift draws RhythmTimeline's moments,
\* which end with the snapshot day's midnight, and never the invented week. Each moment's view
\* places the dot and says how current the numbers are (Freshness in RhythmViews.swift). The
\* same steps and rules as RhythmWidgetBefore, the code before #8.

VARIABLES feedAnswers, cacheDay, cacheAge, drawn, handAtNow, reloadDue, source, says

vars == <<feedAnswers, cacheDay, cacheAge, drawn, handAtNow, reloadDue, source, says>>

\* Today's numbers at most an hour old are current: the dot moves on to now
\* (RhythmViews.swift:334, 339, 353-356). One NextHour leaves them current; two don't.
Current(day, age) == day = "today" /\ age < 2

\* What the view says (RhythmViews.swift:360-364): another day's, or old ones' time.
Says(day, age) == IF day = "earlier" THEN "yesterday" ELSE IF age = 2 THEN "as of" ELSE "nothing"

Init ==
    /\ feedAnswers \in BOOLEAN
    /\ cacheDay = "none"
    /\ cacheAge = 0
    /\ drawn = "placeholder"      \* RhythmWidget.swift:26-27
    /\ handAtNow = FALSE
    /\ reloadDue = TRUE
    /\ source = "none"
    /\ says = "nothing"

TimelineFromFeed ==
    /\ reloadDue                  \* RhythmWidget.swift:39
    /\ feedAnswers                \* SnapshotFeed.swift:28-30
    /\ cacheDay' = "today"        \* SnapshotFeed.swift:31
    /\ cacheAge' = 0
    /\ drawn' = "snapshot"        \* RhythmTimeline.swift:24, RhythmWidget.swift:61
    /\ handAtNow' = TRUE          \* RhythmViews.swift:353-356
    /\ says' = "nothing"
    /\ reloadDue' = FALSE
    /\ source' = "feed"
    /\ UNCHANGED feedAnswers

\* The mini doesn't answer, so the cache is drawn as it is at this moment: the dot moves on
\* only while its numbers are current, and the view says when they're not.
TimelineFromCache ==
    /\ reloadDue                  \* RhythmWidget.swift:39
    /\ ~feedAnswers               \* SnapshotFeed.swift:28-30
    /\ cacheDay # "none"          \* SnapshotFeed.swift:20-21, 35
    /\ drawn' = "snapshot"        \* RhythmTimeline.swift:24, RhythmWidget.swift:61
    /\ handAtNow' = Current(cacheDay, cacheAge)   \* RhythmViews.swift:354
    /\ says' = Says(cacheDay, cacheAge)           \* RhythmViews.swift:360-364
    /\ reloadDue' = FALSE
    /\ source' = "cache"
    /\ UNCHANGED <<feedAnswers, cacheDay, cacheAge>>

\* The mini doesn't answer and there is no cache, so the widget waits for the mini.
TimelineNothingSaved ==
    /\ reloadDue                  \* RhythmWidget.swift:39
    /\ ~feedAnswers               \* SnapshotFeed.swift:28-30
    /\ cacheDay = "none"          \* SnapshotFeed.swift:20, 35
    /\ drawn' = "waiting"         \* RhythmTimeline.swift:24, RhythmWidget.swift:68-72
    /\ handAtNow' = FALSE
    /\ says' = "waiting"
    /\ reloadDue' = FALSE
    /\ source' = "none"
    /\ UNCHANGED <<feedAnswers, cacheDay, cacheAge>>

\* An hour passes within the day: the next moment's view judges the same numbers an hour older.
NextHour ==
    /\ cacheAge' = IF cacheAge < 2 THEN cacheAge + 1 ELSE 2
    /\ handAtNow' = (drawn = "snapshot" /\ Current(cacheDay, cacheAge'))   \* RhythmViews.swift:354
    /\ says' = IF drawn = "snapshot" THEN Says(cacheDay, cacheAge') ELSE says
    /\ reloadDue' = TRUE          \* RefreshPlan.swift:29
    /\ UNCHANGED <<feedAnswers, cacheDay, drawn, source>>

\* Midnight: the timeline's last moment (RefreshPlan.swift:25) shows the numbers as another
\* day's, with the dot at their last hour.
Midnight ==
    /\ cacheDay' = IF cacheDay = "today" THEN "earlier" ELSE cacheDay
    /\ cacheAge' = IF cacheAge < 2 THEN cacheAge + 1 ELSE 2
    /\ handAtNow' = FALSE         \* RhythmViews.swift:334, 354
    /\ says' = IF drawn = "snapshot" THEN "yesterday" ELSE says
    /\ reloadDue' = TRUE          \* RefreshPlan.swift:29
    /\ UNCHANGED <<feedAnswers, drawn, source>>

LeaveTailnet ==
    /\ feedAnswers
    /\ feedAnswers' = FALSE
    /\ UNCHANGED <<cacheDay, cacheAge, drawn, handAtNow, reloadDue, source, says>>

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
NoFakeQuietHours == (drawn = "snapshot" /\ handAtNow /\ cacheDay = "today") => cacheAge < 2

=============================================================================
