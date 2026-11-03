# The plate

Tulipa's one screen. Opening the app fetches the mini's newest snapshot and draws today's plate: the bloom with the
typical day as a pencil line and the hours named at 12p, 6p, 12a and 6a, a straight 24-hour line under it, the day in
plain words, one line per tool from its weekly reading, and when the numbers were last updated. With no snapshot at all,
it waits for the Mac mini.

## Sub-features

- `plate-fetch` opening the app fetches the mini's snapshot and saves it.
- `plate-bloom` shows the bloom: the total in the middle, a petal per tool per hour, the now dot and the four hour names.
- `plate-day-line` shows the 24-hour line, with its own now dot.
- `plate-day` names the numbers' day, as in "Sunday, 1 November".
- `plate-tools` gives each tool a line: "Claude  17% left · resets Tuesday", and a tool at 0% "Grok  out until
  Wednesday 7:02 AM". The lines are one block centered under the rule, and every line starts at the same edge.
- `plate-updated` says when the hub last updated the numbers, "Last updated at 9:52 AM.", that they're the saved ones
  when the phone can't reach the mini, and which Mac hasn't reported since the day began.
- `plate-refresh` fetches again when the plate is pulled down.
- `plate-waiting` says "Waiting for the Mac mini" when the app has never had a snapshot.

## How to get to it (user POV)

- Open Tulipa from the Home Screen. The plate is the first and only screen.
- Pull the plate down to fetch again.

## Driving it with tulipa.sh

Preconditions:

- `tulipa.sh doctor` prints no `FAIL`.

- **Open and fetch.** Run `.claude/skills/verify-tulipa/scripts/tulipa.sh journey plate`. The test opens Tulipa and
  waits for the `Widgets` button and a text that names a day. `plate/result.txt` says `testPlate` passed.
- **Numbers match.** The same command checks `plate/plate-accessibility.txt` against `plate/app-snapshot.json`, the
  snapshot the app saved. The day must read as the snapshot's `date`, each tool's line must start
  "<Tool>  <N>% left" (or "out until" at 0%) from its newest weekly reading, and a line must start
  "Last updated at <h:mm>" with the snapshot's `asOf` in its own time zone. `plate/checks.txt` has only `ok` lines.
- **Proof.** Look at `plate/plate.png`. The bloom has petals and its four hour names, the 24-hour line sits under it, the
  three tools' lines start at one edge, and the day, those lines and the last-updated line read the same as the checks.

## Gotchas

- From midnight until the hub publishes the new day, the app's snapshot is yesterday's, so the plate reads "Last updated
  yesterday at …" and the last-updated check fails. Run the journey once the hub has published the new day.
- The checks use the snapshot the app saved. A journey relaunches the app, and the hub publishes every 15 minutes, so
  the hub's file can be newer.
- No journey drives `plate-refresh`, `plate-waiting`, the saved-numbers wording or the silent-Mac wording yet. The last
  three need the mini out of reach, and the simulator shares the Mac's network, so they can't be staged without cutting
  the Mac's tailnet. `verify-rhythm-widget` and `PlateTests` cover their rules.
- The petals aren't in the accessibility tree. Only the screenshot shows them, and the total ("450M") and the hour names
  are the bloom's only texts.
