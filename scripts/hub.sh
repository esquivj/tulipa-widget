#!/bin/bash
# The mini's hub for the Rhythm widget: a login job that publishes today's snapshot every 15 minutes, a file server on
# 127.0.0.1 for the publish folder, and Tailscale forwarding /tokenwidget to it, tailnet only (never Funnel). The
# Tailscale app is sandboxed and can't serve a folder itself, hence the local server. Each publish first fetches the
# other Macs' ledgers named in feeds.json (scripts/feed.sh). Safe to rerun.
# Usage: scripts/hub.sh install | status | uninstall
set -euo pipefail

LABEL=app.tokenwidget.publish
SERVER_LABEL=app.tokenwidget.serve
PORT=8790
FOLDER="$HOME/Library/Application Support/TokenWidget"
BIN="$FOLDER/bin/ledger"
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"
SERVER_PLIST="$HOME/Library/LaunchAgents/$SERVER_LABEL.plist"
LOG="$HOME/Library/Logs/TokenWidget/publish.log"
SERVER_LOG="$HOME/Library/Logs/TokenWidget/serve.log"
TAILSCALE=/Applications/Tailscale.app/Contents/MacOS/Tailscale
REPO="$(cd "$(dirname "$0")/.." && pwd)"
MACHINE="${TOKEN_WIDGET_MACHINE:-mini}"
EXPECT="${TOKEN_WIDGET_EXPECT:-macbook,mini}"
ZONE="${TOKEN_WIDGET_TZ:-America/Los_Angeles}"
# The widget reads 30 days, and a log untouched for 35 can't change them.
DAYS=35
DOMAIN="gui/$(id -u)"

mask() { sed -E 's/[a-z0-9-]+\.[a-z0-9-]+\.ts\.net/<tailnet host>/g'; }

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

install() {
  (cd "$REPO" && swift build -c release --product ledger >/dev/null)
  mkdir -p "$FOLDER/bin" "$FOLDER/ledgers" "$FOLDER/public" "$(dirname "$LOG")" "$(dirname "$PLIST")"
  cp "$REPO/.build/release/ledger" "$BIN.new"
  mv -f "$BIN.new" "$BIN"
  cat > "$PLIST.new" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>$LABEL</string>
  <key>ProgramArguments</key>
  <array>
    <string>$BIN</string><string>publish</string>
    <string>--machine</string><string>$MACHINE</string>
    <string>--expect</string><string>$EXPECT</string>
    <string>--tz</string><string>$ZONE</string>
    <string>--days</string><string>$DAYS</string>
  </array>
  <key>StartInterval</key><integer>900</integer>
  <key>RunAtLoad</key><true/>
  <key>ProcessType</key><string>Background</string>
  <key>LowPriorityIO</key><true/>
  <key>StandardOutPath</key><string>$LOG</string>
  <key>StandardErrorPath</key><string>$LOG</string>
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
  <key>StandardOutPath</key><string>$SERVER_LOG</string>
  <key>StandardErrorPath</key><string>$SERVER_LOG</string>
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
  "$TAILSCALE" serve --bg --yes --set-path /tokenwidget "http://127.0.0.1:$PORT" | mask
  echo "installed $LABEL (every 15 minutes) and $SERVER_LABEL (127.0.0.1:$PORT), forwarded at /tokenwidget, tailnet only"
}

status() {
  for label in "$LABEL" "$SERVER_LABEL"; do
    echo "$label:"
    launchctl print "$DOMAIN/$label" 2>/dev/null | grep -E '^\s+(state|runs|last exit code) =' | head -3 || echo "  not loaded"
  done
  "$TAILSCALE" serve status 2>&1 | mask
  if [ -f "$FOLDER/public/snapshot.json" ]; then
    echo "snapshot written $(stat -f '%Sm' -t '%Y-%m-%d %H:%M:%S' "$FOLDER/public/snapshot.json")"
  else
    echo "no snapshot yet"
  fi
  for ledger in "$FOLDER"/ledgers/ledger-*.jsonl; do
    [ -f "$ledger" ] || continue
    name=$(basename "$ledger" .jsonl)
    echo "${name#ledger-} ledger: collected $(stat -f '%Sm' -t '%Y-%m-%d %H:%M:%S' "$ledger"), $(wc -l < "$ledger" | tr -d ' ') rows"
  done
  if [ -f "$FOLDER/feeds.json" ]; then
    echo "feeds (scripts/feed.sh): $(tr -d '\n' < "$FOLDER/feeds.json" | tr -s ' ' | mask)"
  fi
}

uninstall() {
  for label in "$LABEL" "$SERVER_LABEL"; do unload "$label" || true; done
  rm -f "$PLIST" "$SERVER_PLIST"
  "$TAILSCALE" serve --https=443 --set-path /tokenwidget off 2>&1 | mask || true
  echo "removed $LABEL, $SERVER_LABEL and the /tokenwidget serve path; the publish folder and ledgers are kept"
}

case "${1:-}" in
  install) install ;;
  status) status ;;
  uninstall) uninstall ;;
  *) echo "usage: $0 install | status | uninstall" >&2; exit 1 ;;
esac
