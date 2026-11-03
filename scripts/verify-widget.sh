#!/bin/bash
# The Rhythm widget against Juan's three rules (docs/statechart/README.md). TLC, the TLA+ model checker, checks
# that docs/statechart/RhythmWidget.tla keeps the rules and that the model of the code before #8 breaks exactly them. The
# state graph TLC finds must be the committed docs/statechart/RhythmWidget.graph.json, and RhythmModelReplayTests replays
# every step of it through RhythmKit's real code.
#
#   scripts/verify-widget.sh                 # the check
#   scripts/verify-widget.sh --update-graph  # after an intended change to the model: rewrite the committed graph
#   scripts/verify-widget.sh --mutants       # also break the code three ways in a copy, and see the replay catch each
#   scripts/verify-widget.sh --fetch         # download the pinned TLC and Java first if they aren't cached
#
# TLC and Java are pinned by version and sha256, and kept in ~/Library/Caches/TokenWidget/verify-tools. TLA2TOOLS and
# JAVA point at other copies of tla2tools.jar and of a Java 11 or later.
set -euo pipefail
cd "$(dirname "$0")/.."
ROOT=$(pwd)

update=0 mutants=0 fetch=0
for arg in "$@"; do
  case "$arg" in
    --update-graph) update=1 ;;
    --mutants) mutants=1 ;;
    --fetch) fetch=1 ;;
    *) echo "usage: scripts/verify-widget.sh [--update-graph] [--mutants] [--fetch]" >&2; exit 2 ;;
  esac
done

TOOLS="$HOME/Library/Caches/TokenWidget/verify-tools"
TLA_URL=https://github.com/tlaplus/tlaplus/releases/download/v1.7.4/tla2tools.jar
TLA_SHA=936a262061c914694dfd669a543be24573c45d5aa0ff20a8b96b23d01e050e88
JRE_URL=https://github.com/adoptium/temurin21-binaries/releases/download/jdk-21.0.13%2B9/OpenJDK21U-jre_aarch64_mac_hotspot_21.0.13_9.tar.gz
JRE_SHA=225bab0a09491ef06835488cd942f5d2befa9a0410a2484f0c8bbcf7506ec09a
MODEL=docs/statechart
OUT="$ROOT/.build/verify"
mkdir -p "$OUT"

fail() { echo "verify-widget: $*" >&2; exit 1; }

# pinned URL SHA FILE: FILE is the pinned download, fetched only with --fetch.
pinned() {
  local url=$1 sha=$2 file=$3
  if [[ ! -f "$file" ]]; then
    (( fetch )) || fail "$(basename "$file") isn't in $TOOLS. Rerun with --fetch to download it from $url, or set TLA2TOOLS and JAVA."
    mkdir -p "$TOOLS"
    curl -fsSL -o "$file.part" "$url"
    mv "$file.part" "$file"
  fi
  [[ "$(shasum -a 256 "$file" | cut -d' ' -f1)" == "$sha" ]] || fail "$file isn't the pinned build (sha256 $sha). Delete it and rerun with --fetch."
}

if [[ -n "${TLA2TOOLS:-}" ]]; then
  JAR=$TLA2TOOLS
else
  JAR="$TOOLS/tla2tools-v1.7.4.jar"
  pinned "$TLA_URL" "$TLA_SHA" "$JAR"
fi
if [[ -z "${JAVA:-}" ]]; then
  [[ "$(uname -m)" == arm64 ]] || fail "the pinned Java is for Apple silicon. Set JAVA to a Java 11 or later."
  tarball="$TOOLS/OpenJDK21U-jre_aarch64_mac_hotspot_21.0.13_9.tar.gz"
  pinned "$JRE_URL" "$JRE_SHA" "$tarball"
  JAVA="$TOOLS/jdk-21.0.13+9-jre/Contents/Home/bin/java"
  [[ -x "$JAVA" ]] || tar -xzf "$tarball" -C "$TOOLS"
fi

# tlc NAME ARGS...: TLC on docs/statechart/NAME.tla with NAME.cfg. Its output goes to .build/verify/NAME.txt.
tlc() {
  local name=$1
  shift
  rm -rf "$OUT/tlc-$name"
  (cd "$MODEL" && "$JAVA" -XX:+UseParallelGC -cp "$JAR" tlc2.TLC -workers 1 -metadir "$OUT/tlc-$name" "$@" \
    -config "$name.cfg" "$name.tla") > "$OUT/$name.txt" 2>&1
}

rules=$(awk '$1 == "INVARIANT" { print $2 }' "$MODEL/RhythmWidget.cfg" | sort | xargs)

# Today's model keeps every rule in every state it can reach.
if ! tlc RhythmWidget -dump dot,actionlabels "$OUT/RhythmWidget.dot" || grep -q "is violated" "$OUT/RhythmWidget.txt" \
  || ! grep -q "Model checking completed. No error has been found." "$OUT/RhythmWidget.txt"; then
  cat "$OUT/RhythmWidget.txt" >&2
  fail "TLC finds RhythmWidget.tla breaking a rule, or can't check it (above)."
fi
states=$(grep -oE '[0-9]+ distinct states found' "$OUT/RhythmWidget.txt" | grep -oE '^[0-9]+')
echo "TLC: RhythmWidget.tla keeps $rules in all $states states it can reach."

# The model of the code before #8 still breaks each rule: proof the rules can fail.
tlc RhythmWidgetBefore -continue || true
broken=$(grep -oE 'Invariant [A-Za-z]+ is violated' "$OUT/RhythmWidgetBefore.txt" | awk '{ print $2 }' | sort -u | xargs)
if [[ "$broken" != "$rules" ]] || ! grep -q "Model checking completed" "$OUT/RhythmWidgetBefore.txt"; then
  cat "$OUT/RhythmWidgetBefore.txt" >&2
  fail "RhythmWidgetBefore.tla should break exactly $rules and breaks ${broken:-none}."
fi
echo "TLC: RhythmWidgetBefore.tla, the code before #8, breaks $broken, as it should."

# The graph the replay walks is the one TLC finds.
swift scripts/tlc-graph.swift "$MODEL/RhythmWidget.tla" "$OUT/RhythmWidget.dot" > "$OUT/RhythmWidget.graph.json"
if ! cmp -s "$OUT/RhythmWidget.graph.json" "$MODEL/RhythmWidget.graph.json"; then
  if (( update )); then
    cp "$OUT/RhythmWidget.graph.json" "$MODEL/RhythmWidget.graph.json"
    echo "Rewrote $MODEL/RhythmWidget.graph.json from TLC's graph. Review its diff before you commit it."
  else
    diff -u "$MODEL/RhythmWidget.graph.json" "$OUT/RhythmWidget.graph.json" | head -40 >&2 || true
    fail "TLC's state graph isn't the committed $MODEL/RhythmWidget.graph.json (above)." \
      "If the model change is intended, rerun with --update-graph."
  fi
fi

# Every step of the graph through RhythmKit. Its output goes to .build/verify/replay.txt.
if ! swift test --filter RhythmModelReplayTests > "$OUT/replay.txt" 2>&1; then
  grep -vE '^\[[0-9]+/[0-9]+\] |^Building for|^Build complete' "$OUT/replay.txt" >&2
  fail "the replay finds the code breaking a rule or showing what the model doesn't (above)." \
    ".claude/skills/verify-rhythm-widget says how to tell a bug in the code from a model that needs updating."
fi
echo "Swift: $(grep -oE 'Replayed .*' "$OUT/replay.txt")"

# Each rule fails on a broken copy of the code: the replay still bites.
if (( mutants )); then
  copy="$OUT/mutants/src"
  rm -rf "$copy"
  mkdir -p "$copy/docs"
  cp -R Package.swift Sources Tests "$copy/"
  cp -R "$MODEL" "$copy/docs/"
  # mutant RULE FILE TEXT BROKEN: FILE with TEXT made BROKEN must fail the replay on RULE.
  mutant() {
    local rule=$1 file=$2 text=$3 broken=$4
    [[ "$(grep -cF -- "$text" "$file")" == 1 ]] || fail "$file no longer has \"$text\" once, so the $rule mutant needs updating."
    TEXT=$text BROKEN=$broken perl -pi -e 's/\Q$ENV{TEXT}\E/$ENV{BROKEN}/' "$copy/$file"
    if swift test --package-path "$copy" --scratch-path "$OUT/mutants/build" --filter RhythmModelReplayTests > "$OUT/mutants/$rule.txt" 2>&1; then
      fail "with \"$broken\" in $file the replay still passes, so it no longer catches a break of $rule."
    fi
    grep -q "$rule: " "$OUT/mutants/$rule.txt" || fail "with \"$broken\" in $file the replay fails without naming $rule: see $OUT/mutants/$rule.txt."
    cp "$file" "$copy/$file"
    echo "Mutant: \"$broken\" in $file breaks $rule, and the replay says so."
  }
  mutant NoInventedWeek Sources/RhythmKit/RhythmTimeline.swift \
    'SnapshotFeed.latest(from: url, cache: cache), now: now)' 'SnapshotFeed.latest(from: url, cache: cache) ?? .sample, now: now)'
  mutant NoOtherDayAsToday Sources/RhythmKit/RhythmViews.swift 'if date < today {' 'if false, date < today {'
  mutant NoFakeQuietHours Sources/RhythmKit/RhythmViews.swift 'now.timeIntervalSince(asOf) > 3600' 'now.timeIntervalSince(asOf) > 3 * 3600'
fi
echo "verify-widget: the widget keeps Juan's three rules."
