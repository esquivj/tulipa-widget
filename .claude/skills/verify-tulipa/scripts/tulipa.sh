#!/bin/bash
# The verify-tulipa skill's helper: Tulipa on a simulator of its own, driven by the TulipaUITests journeys.
# Usage: tulipa.sh launch | doctor | journey <plate|widgets|home-widget|week-widget> | shot <name> | cleanup
set -eu

ROOT=$(git rev-parse --show-toplevel)
cd "$ROOT"
DERIVED="$ROOT/.build/verify-tulipa"
STATE="$DERIVED/run"
PRODUCTS="$DERIVED/Build/Products/Debug-iphonesimulator"
APP=app.tokenwidget.ios
DEVICE_TYPE="${TULIPA_DEVICE_TYPE:-com.apple.CoreSimulator.SimDeviceType.iPhone-18-Pro}"
HUB="$HOME/Library/Application Support/TokenWidget/public/snapshot.json"

say() { printf '%s\n' "$*"; }
die() { printf 'tulipa.sh: %s\n' "$*" >&2; exit 1; }
saved() { cat "$STATE/$1" 2>/dev/null || true; }
as_of() { jq -r '.asOf // empty' "$1" 2>/dev/null || true; }

device_field() {
  xcrun simctl list devices -j | jq -r --arg u "$1" --arg f "$2" '[.devices[][] | select(.udid == $u) | .[$f]][0] // "missing"'
}

# The snapshot the app saved after its last fetch from the mini.
app_snapshot() {
  local c
  c=$(xcrun simctl get_app_container "$1" "$APP" data 2>/dev/null) || return 0
  if [ -f "$c/Library/Caches/snapshot.json" ]; then echo "$c/Library/Caches/snapshot.json"; fi
}

# The snapshot the widget extension saved. The simulator runs the extension outside its own container, so its Caches
# folder is the device's.
widget_snapshot() {
  local f="$HOME/Library/Developer/CoreSimulator/Devices/$1/data/Library/Caches/snapshot.json"
  if [ -f "$f" ]; then echo "$f"; fi
}

bundle_hash() {
  (cd "$1" && find . -type f \( -name TokenWidget -o -name RhythmWidget -o -name '*.debug.dylib' \) | sort |
    xargs shasum -a 256 | shasum -a 256 | cut -c1-16)
}

require_run() {
  UDID=$(saved device)
  EVIDENCE=$(saved evidence)
  [ -n "$UDID" ] || die "this checkout has no run: launch first"
  [ "$(device_field "$UDID" state)" = Booted ] || die "the run's simulator $UDID isn't booted: cleanup, then launch"
}

launch() {
  [ -f Config.local.xcconfig ] || die "Config.local.xcconfig is missing: copy it in from ~/token-widget, and never print it"
  local old stamp ev udid snap="" tries=0
  old=$(saved device)
  if [ -n "$old" ] && [ "$(device_field "$old" state)" != missing ]; then
    die "this checkout's run on $old is still up: cleanup first"
  fi
  stamp=$(date +%Y%m%d-%H%M%S)
  ev="$ROOT/shots/verify-tulipa/$stamp"
  mkdir -p "$ev" "$STATE"
  xcodegen generate --quiet
  udid=$(xcrun simctl create "Tulipa Verify $stamp" "$DEVICE_TYPE")
  echo "$udid" > "$STATE/device"
  echo "$ev" > "$STATE/evidence"
  git rev-parse HEAD > "$STATE/commit"
  say "simulator $udid, booting headless"
  xcrun simctl boot "$udid"
  xcrun simctl bootstatus "$udid" -b > /dev/null
  say "building the app, its widget and the journeys, signed to run locally (log: ${ev#"$ROOT"/}/build.log)"
  xcodebuild build-for-testing -project TokenWidget.xcodeproj -scheme TulipaUITests \
    -destination "platform=iOS Simulator,id=$udid" -derivedDataPath "$DERIVED" > "$ev/build.log" 2>&1 ||
    die "the build failed: see ${ev#"$ROOT"/}/build.log"
  xcrun simctl install "$udid" "$PRODUCTS/TokenWidget.app"
  xcrun simctl launch "$udid" "$APP" > /dev/null
  until [ -n "$snap" ] || [ $tries -ge 60 ]; do
    sleep 0.5
    tries=$((tries + 1))
    snap=$(app_snapshot "$udid")
  done
  [ -n "$snap" ] || die "not ready: the app saved no snapshot from the mini within 30 seconds. Run doctor."
  say "ready: Tulipa runs on $udid with the snapshot of $(as_of "$snap"). Evidence goes to ${ev#"$ROOT"/}"
}

doctor() {
  local fail=0 udid host served snap age c
  udid=$(saved device)
  if [ -z "$udid" ]; then
    say "FAIL  this checkout has no run: launch first"
    fail=1
  else
    case "$(device_field "$udid" state)" in
      Booted) say "ok    the run's simulator $udid is booted" ;;
      missing) say "FAIL  the run's simulator $udid is gone: cleanup, then launch"; fail=1 ;;
      *) say "FAIL  the run's simulator $udid isn't booted: cleanup, then launch"; fail=1 ;;
    esac
    case "$(device_field "$udid" name)" in
      "Tulipa Verify "*) say "ok    it's this skill's own: $(device_field "$udid" name)" ;;
      *) say "FAIL  it isn't named Tulipa Verify, so it isn't this skill's to drive"; fail=1 ;;
    esac
    c=$(xcrun simctl get_app_container "$udid" "$APP" 2>/dev/null || true)
    if [ -n "$c" ] && [ "$(bundle_hash "$c")" = "$(bundle_hash "$PRODUCTS/TokenWidget.app")" ]; then
      say "ok    the installed app is the build in .build/verify-tulipa"
    else
      say "FAIL  the installed app isn't the build in .build/verify-tulipa: cleanup, then launch"
      fail=1
    fi
    if [ "$(saved commit)" = "$(git rev-parse HEAD)" ]; then
      say "ok    the build is from HEAD, $(git rev-parse --short HEAD)"
    else
      say "FAIL  HEAD moved since the build: cleanup, then launch"
      fail=1
    fi
    if [ -n "$(git status --porcelain -- Apps Sources project.yml)" ]; then
      say "note  Apps, Sources or project.yml have uncommitted changes; the build has only those made before launch"
    fi
  fi
  if [ -f "$HUB" ]; then
    age=$(($(date +%s) - $(stat -f %m "$HUB")))
    if [ "$age" -le 1200 ]; then
      say "ok    the hub published $((age / 60)) min ago: $(as_of "$HUB")"
    else
      say "FAIL  the hub's snapshot is $((age / 60)) min old: scripts/hub.sh status"
      fail=1
    fi
  else
    say "FAIL  this Mac has no hub snapshot: scripts/hub.sh status"
    fail=1
  fi
  host=$(sed -n 's/^TOKEN_WIDGET_FEED_HOST *= *//p' Config.local.xcconfig 2>/dev/null | tr -d '[:space:]')
  served=""
  if [ -n "$host" ]; then served=$(curl -s -m 8 "https://$host/tokenwidget/snapshot.json" | jq -r '.asOf // empty' 2>/dev/null || true); fi
  if [ -n "$served" ]; then
    say "ok    the mini serves the snapshot over the tailnet: $served"
  else
    say "FAIL  the feed host in Config.local.xcconfig doesn't answer with a snapshot"
    fail=1
  fi
  if [ -n "$udid" ] && [ "$(device_field "$udid" state)" = Booted ]; then
    snap=$(app_snapshot "$udid")
    if [ -z "$snap" ]; then
      say "FAIL  the app hasn't saved a snapshot"
      fail=1
    elif [ "$(as_of "$snap")" = "$served" ]; then
      say "ok    the app's copy is the one the mini serves"
    else
      say "note  the app's copy is from $(as_of "$snap") and the mini's from $served: the app fetches when it opens"
    fi
  fi
  return $fail
}

# Exports a result bundle's attachments into the journey's folder, named as the journey named them.
keep_attachments() {
  local bundle=$1 out=$2 file human
  [ -d "$bundle" ] || return 0
  xcrun xcresulttool export attachments --path "$bundle" --output-path "$out/raw" > /dev/null 2>&1 || return 0
  jq -r '.[].attachments[] | [.exportedFileName, .suggestedHumanReadableName] | @tsv' "$out/raw/manifest.json" |
    while IFS=$'\t' read -r file human; do
      case "$human" in *_0_*) mv "$out/raw/$file" "$out/$(printf '%s' "$human" | sed -E 's/_0_[0-9A-F-]+//')" ;; esac
    done
}

expect_label() {
  if grep -qF "label: '$3" "$1"; then say "ok    $2: \"$3\""; else say "FAIL  $2: no label starts \"$3\""; fi
}

# Each tool's line as the plate words it, from the weekly readings in a snapshot (UsageRow.rows, percentLeft).
TOOL_LINES='[{v: "anthropic", n: "Claude"}, {v: "openai", n: "Codex"}, {v: "xai", n: "Grok"}][] as $t
  | ([.limits[] | select(.vendor == $t.v and .window == "weekly")] | max_by(.time)) as $r
  | if $r == null then [$t.n, "\($t.n)  no reading yet"]
    else (if ($r.resetsAt // "9999") <= $now then 100 else ([0, ([100, 100 - $r.usedPercent] | min)] | max) end) as $left
      | if $left < 0.5 then [$t.n, "\($t.n)  out until"] else [$t.n, "\($t.n)  \($left | round)% left"] end
    end
  | @tsv'

# The plate shows the day and the tools' lines of the snapshot the app saved, and the time the hub last updated them.
plate_checks() {
  local out=$1 tree="$1/plate-accessibility.txt" snap tool line updated
  snap=$(app_snapshot "$UDID")
  if [ ! -f "$tree" ] || [ -z "$snap" ]; then
    say "FAIL  the plate's accessibility tree or the app's snapshot is missing" | tee "$out/checks.txt"
    return 1
  fi
  cp "$snap" "$out/app-snapshot.json"
  updated=$(TZ=UTC date -j -f %Y-%m-%dT%H:%M:%S "$(as_of "$snap" | cut -c1-19)" +%s)
  {
    expect_label "$tree" "the day" "$(date -j -f %Y-%m-%d "$(jq -r .date "$snap")" "+%A, %-d %B")"
    jq -r --arg now "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$TOOL_LINES" "$snap" |
      while IFS=$'\t' read -r tool line; do expect_label "$tree" "$tool's line" "$line"; done
    expect_label "$tree" "when the numbers were last updated" \
      "Last updated at $(TZ="$(jq -r .timeZone "$snap")" date -r "$updated" +%-I:%M)"
  } > "$out/checks.txt"
  cat "$out/checks.txt"
  ! grep -q '^FAIL' "$out/checks.txt"
}

# The placed widget fetched the mini's snapshot itself and returned views every time WidgetKit asked.
widget_checks() {
  local out=$1 started=$2 snap empty
  snap=$(widget_snapshot "$UDID")
  empty=$(xcrun simctl spawn "$UDID" log show --start "$(date -r "$started" '+%Y-%m-%d %H:%M:%S')" --style compact \
    --predicate 'process == "RhythmWidget" AND eventMessage CONTAINS "Code=1101"' 2>/dev/null | grep -c "Code=1101" || true)
  {
    if [ -z "$snap" ]; then
      say "FAIL  the widget saved no snapshot of its own"
    elif [ "$(stat -f %m "$snap")" -lt "$started" ]; then
      say "FAIL  the widget's saved snapshot predates this journey"
    else
      cp "$snap" "$out/widget-snapshot.json"
      say "ok    the widget fetched the snapshot of $(as_of "$snap") itself"
    fi
    if [ "$empty" = 0 ]; then
      say "ok    the widget returned views every time WidgetKit asked"
    else
      say "FAIL  the widget returned no views $empty times (CHSErrorDomain 1101)"
    fi
  } > "$out/checks.txt"
  cat "$out/checks.txt"
  ! grep -q '^FAIL' "$out/checks.txt"
}

journey() {
  local name="${1:-}" test out bundle started status=passed
  case "$name" in
    plate) test=testPlate ;;
    widgets) test=testWidgetsSheet ;;
    home-widget) test=testHomeScreenWidget ;;
    week-widget) test=testWeekWidget ;;
    *) die "journey plate | widgets | home-widget | week-widget" ;;
  esac
  require_run
  out="$EVIDENCE/$name"
  bundle="$EVIDENCE/$name.xcresult"
  rm -rf "$out" "$bundle"
  mkdir -p "$out"
  started=$(date +%s)
  say "driving $name on $UDID"
  xcodebuild test-without-building -project TokenWidget.xcodeproj -scheme TulipaUITests \
    -destination "platform=iOS Simulator,id=$UDID" -derivedDataPath "$DERIVED" -resultBundlePath "$bundle" \
    -only-testing:"TulipaUITests/TulipaJourneys/$test" > "$out/xcodebuild.log" 2>&1 || status=failed
  keep_attachments "$bundle" "$out"
  grep -E ": error: |Test Case .*(passed|failed)" "$out/xcodebuild.log" > "$out/result.txt" || true
  cat "$out/result.txt"
  case "$name" in
    plate) plate_checks "$out" || status=failed ;;
    home-widget | week-widget) widget_checks "$out" "$started" || status=failed ;;
  esac
  say "$name: $status. Evidence in ${out#"$ROOT"/}"
  [ "$status" = passed ]
}

shot() {
  local name="${1:-}"
  [ -n "$name" ] || die "shot <name>"
  require_run
  xcrun simctl io "$UDID" screenshot "$EVIDENCE/$name.png" > /dev/null 2>&1
  say "kept ${EVIDENCE#"$ROOT"/}/$name.png"
}

cleanup() {
  local udid ev
  udid=$(saved device)
  ev=$(saved evidence)
  if [ -n "$udid" ] && [ "$(device_field "$udid" state)" != missing ]; then
    case "$(device_field "$udid" name)" in
      "Tulipa Verify "*) ;;
      *) die "$udid isn't named Tulipa Verify: not deleting it" ;;
    esac
    xcrun simctl shutdown "$udid" > /dev/null 2>&1 || true
    xcrun simctl delete "$udid"
    say "deleted the run's simulator $udid"
  fi
  rm -f "$STATE/device" "$STATE/evidence" "$STATE/commit"
  if [ -n "$ev" ] && [ -d "$ev" ]; then
    say "evidence kept: ${ev#"$ROOT"/} ($(find "$ev" -type f | wc -l | tr -d ' ') files)"
  fi
}

case "${1:-}" in
  launch) launch ;;
  doctor) doctor ;;
  journey) journey "${2:-}" ;;
  shot) shot "${2:-}" ;;
  cleanup) cleanup ;;
  *) say "usage: tulipa.sh launch | doctor | journey <plate|widgets|home-widget|week-widget> | shot <name> | cleanup"; exit 2 ;;
esac
