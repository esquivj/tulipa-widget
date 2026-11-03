#!/bin/bash
# Another Mac's feed for the Rhythm widget, set up from the mini over SSH. That Mac collects its own ledger every 15
# minutes into a publish folder, serves the folder on 127.0.0.1, and Tailscale forwards /tokenwidget to it, tailnet only
# (never Funnel). Only numbers are served, never message text. The mini's publish fetches the ledger first; deploy
# names its URL in the hub's feeds.json, outside git. Safe to rerun.
# Usage: scripts/feed.sh deploy | status | uninstall
set -euo pipefail

HOST="${TOKEN_WIDGET_FEED_SSH:-macbook}"
MACHINE="${TOKEN_WIDGET_FEED_MACHINE:-macbook}"
REPO="$(cd "$(dirname "$0")/.." && pwd)"
FEEDS="$HOME/Library/Application Support/TokenWidget/feeds.json"
SSH=(ssh -o BatchMode=yes -o ConnectTimeout=10 "$HOST")

mask() { sed -E 's/[a-z0-9-]+\.[a-z0-9-]+\.ts\.net/<tailnet host>/g'; }

# What the other Mac runs, given an action and its machine name. It reads nothing else from stdin, which carries it.
remote_script() {
  cat <<'REMOTE'
set -euo pipefail
ACTION="$1"
MACHINE="$2"
FOLDER="$HOME/Library/Application Support/TokenWidget"
BIN="$FOLDER/bin/ledger"
LEDGER="$FOLDER/public/ledger-$MACHINE.jsonl"
# The widget reads 30 days, and a log untouched for 35 can't change them. The cache keeps unchanged logs from being read again.
DAYS=35
CACHE="$FOLDER/cache/collect.json"
LABEL=app.tokenwidget.collect
SERVER_LABEL=app.tokenwidget.serve
PORT=8790
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"
SERVER_PLIST="$HOME/Library/LaunchAgents/$SERVER_LABEL.plist"
LOGS="$HOME/Library/Logs/TokenWidget"
TAILSCALE=/Applications/Tailscale.app/Contents/MacOS/Tailscale
DOMAIN="gui/$(id -u)"

# Unload a job and wait for launchd to finish tearing it down; loading it again too soon fails with error 5.
unload() {
  launchctl bootout "$DOMAIN/$1" 2>/dev/null || true
  for _ in $(seq 1 40); do
    launchctl print "$DOMAIN/$1" >/dev/null 2>&1 || return 0
    sleep 0.25
  done
  echo "launchd still has $1 after 10 seconds" >&2
  return 1
}

case "$ACTION" in
  install)
    mkdir -p "$FOLDER/public" "$LOGS" "$(dirname "$PLIST")"
    chmod 755 "$BIN.new"
    mv -f "$BIN.new" "$BIN"
    cat > "$PLIST.new" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>$LABEL</string>
  <key>ProgramArguments</key>
  <array>
    <string>$BIN</string><string>collect</string>
    <string>--machine</string><string>$MACHINE</string>
    <string>--out</string><string>$LEDGER</string>
    <string>--days</string><string>$DAYS</string>
    <string>--cache</string><string>$CACHE</string>
  </array>
  <key>StartInterval</key><integer>900</integer>
  <key>RunAtLoad</key><true/>
  <key>ProcessType</key><string>Background</string>
  <key>LowPriorityIO</key><true/>
  <key>StandardOutPath</key><string>$LOGS/collect.log</string>
  <key>StandardErrorPath</key><string>$LOGS/collect.log</string>
</dict>
</plist>
PLIST
    cat > "$SERVER_PLIST.new" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>$SERVER_LABEL</string>
  <key>ProgramArguments</key>
  <array>
    <string>/usr/bin/python3</string><string>-m</string><string>http.server</string><string>$PORT</string>
    <string>--bind</string><string>127.0.0.1</string>
    <string>--directory</string><string>$FOLDER/public</string>
  </array>
  <key>RunAtLoad</key><true/>
  <key>KeepAlive</key><true/>
  <key>ProcessType</key><string>Background</string>
  <key>StandardOutPath</key><string>$LOGS/serve.log</string>
  <key>StandardErrorPath</key><string>$LOGS/serve.log</string>
</dict>
</plist>
PLIST
    plutil -lint -s "$PLIST.new"
    plutil -lint -s "$SERVER_PLIST.new"
    mv -f "$PLIST.new" "$PLIST"
    mv -f "$SERVER_PLIST.new" "$SERVER_PLIST"
    for label in "$LABEL" "$SERVER_LABEL"; do unload "$label"; done
    launchctl bootstrap "$DOMAIN" "$PLIST"
    launchctl bootstrap "$DOMAIN" "$SERVER_PLIST"
    "$TAILSCALE" serve --bg --yes --set-path /tokenwidget "http://127.0.0.1:$PORT" </dev/null >&2
    "$TAILSCALE" status --json </dev/null | /usr/bin/python3 -c 'import json, sys; print(json.load(sys.stdin)["Self"]["DNSName"].rstrip("."))'
    ;;
  status)
    for label in "$LABEL" "$SERVER_LABEL"; do
      echo "$label:"
      launchctl print "$DOMAIN/$label" 2>/dev/null | grep -E '^\s+(state|runs|last exit code) =' | head -3 || echo "  not loaded"
    done
    "$TAILSCALE" serve status </dev/null 2>&1
    if [ -f "$LEDGER" ]; then
      echo "ledger collected $(stat -f '%Sm' -t '%Y-%m-%d %H:%M:%S' "$LEDGER"), $(wc -l < "$LEDGER" | tr -d ' ') rows"
    else
      echo "no ledger yet"
    fi
    ;;
  uninstall)
    for label in "$LABEL" "$SERVER_LABEL"; do unload "$label" || true; done
    rm -f "$PLIST" "$SERVER_PLIST"
    "$TAILSCALE" serve --https=443 --set-path /tokenwidget off </dev/null >/dev/null 2>&1 || true
    echo "removed $LABEL, $SERVER_LABEL and the /tokenwidget serve path; the binary and the ledger are kept"
    ;;
esac
REMOTE
}

# The mini's feeds.json: this Mac's entry set to a URL, or removed when given none.
set_feed() {
  mkdir -p "$(dirname "$FEEDS")"
  /usr/bin/python3 - "$FEEDS" "$MACHINE" "${1:-}" <<'PY'
import json, os, sys
path, machine, url = sys.argv[1:4]
feeds = json.load(open(path)) if os.path.exists(path) else {}
if url:
    feeds[machine] = url
else:
    feeds.pop(machine, None)
with open(path + '.new', 'w') as f:
    json.dump(feeds, f, indent=2, sort_keys=True)
    f.write('\n')
os.replace(path + '.new', path)
PY
}

deploy() {
  (cd "$REPO" && swift build -c release --product ledger >/dev/null)
  "${SSH[@]}" 'mkdir -p "$HOME/Library/Application Support/TokenWidget/bin" && cat > "$HOME/Library/Application Support/TokenWidget/bin/ledger.new"' < "$REPO/.build/release/ledger"
  local host
  host=$(remote_script | "${SSH[@]}" bash -s -- install "$MACHINE" 2> >(mask >&2) | tail -1)
  case "$host" in
    *.ts.net) ;;
    *) echo "$HOST didn't give its tailnet name" >&2; exit 1 ;;
  esac
  set_feed "https://$host/tokenwidget/ledger-$MACHINE.jsonl"
  echo "installed app.tokenwidget.collect (every 15 minutes) and app.tokenwidget.serve on $HOST, forwarded at /tokenwidget, tailnet only; the mini's publish now fetches $MACHINE's ledger first"
}

status() {
  remote_script | "${SSH[@]}" bash -s -- status "$MACHINE" 2>&1 | mask
  local url=""
  [ -f "$FEEDS" ] && url=$(/usr/bin/python3 -c 'import json, sys; print(json.load(open(sys.argv[1])).get(sys.argv[2], ""))' "$FEEDS" "$MACHINE")
  if [ -z "$url" ]; then
    echo "the mini has no feed for $MACHINE"
    return
  fi
  local head
  head=$(curl -sS -I -m 20 "$url" 2>&1 | tr -d '\r' || true)
  echo "from the mini: $(echo "$head" | head -1), $(echo "$head" | grep -i '^last-modified:' || echo 'no Last-Modified')" | mask
}

uninstall() {
  remote_script | "${SSH[@]}" bash -s -- uninstall "$MACHINE" 2>&1 | mask
  set_feed ""
  echo "the mini no longer fetches $MACHINE's ledger; its last copy stays in ledgers/"
}

case "${1:-}" in
  deploy) deploy ;;
  status) status ;;
  uninstall) uninstall ;;
  *) echo "usage: $0 deploy | status | uninstall" >&2; exit 1 ;;
esac
