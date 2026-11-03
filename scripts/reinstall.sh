#!/bin/bash
# Keeps Rhythm alive on Juan's iPhone. The free Personal Team signs profiles that expire 7 days after they're made, so
# inside the last 2 days this rebuilds signed with fresh profiles and reinstalls over the cable or Wi-Fi. Outside that
# window, or with the phone unreachable, it changes nothing and says why. Safe to rerun.
# Usage: scripts/reinstall.sh [run [--force] | status | install-job | uninstall-job]
set -euo pipefail

REPO="$(cd "$(dirname "$0")/.." && pwd)"
FOLDER="$HOME/Library/Application Support/TokenWidget"
STATE="$FOLDER/install.json"
LOG_DIR="$HOME/Library/Logs/TokenWidget"
LABEL=app.tokenwidget.reinstall
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"
DERIVED="$REPO/.build/xcode-signed"
APP="$DERIVED/Build/Products/Debug-iphoneos/TokenWidget.app"
BUNDLE=app.tokenwidget.ios
PROFILES="$HOME/Library/Developer/Xcode/UserData/Provisioning Profiles"
WINDOW_SECONDS=$((2 * 24 * 3600))
DOMAIN="gui/$(id -u)"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

say() { echo "$(date '+%Y-%m-%d %H:%M:%S') $*"; }

notify() {
  say "$1"
  [ -n "${TOKEN_WIDGET_QUIET:-}" ] || osascript -e "display notification \"$1\" with title \"Rhythm\"" >/dev/null 2>&1 || true
}

# The physical iPhone: cable first, then Wi-Fi. The Mac lists itself as iOS devices too ("sameMachine"); building for
# one of those quietly makes a simulator build.
phone() {
  if [ -n "${TOKEN_WIDGET_UDID:-}" ]; then echo "$TOKEN_WIDGET_UDID"; return; fi
  xcrun devicectl list devices --json-output "$WORK/devices.json" >/dev/null 2>&1 || return 0
  jq -r '[.result.devices[]
          | select(.hardwareProperties.platform == "iOS" and (.connectionProperties.transportType // "") != "sameMachine")]
         | sort_by(if .connectionProperties.transportType == "wired" then 0 else 1 end)
         | .[0].hardwareProperties.udid // empty' "$WORK/devices.json"
}

profile_field() { plutil -extract "$2" raw -o - "$1" 2>/dev/null; }

# Xcode signs with its cached team profile for as long as that's valid, so a build inside the window kept the old expiry.
# With the app's and the widget's cached profiles set aside, the build fetches fresh ones from Apple, good for 7
# days from then. A failed build puts the old ones back.
set_aside_profiles() {
  local file
  mkdir -p "$WORK/profiles"
  for file in "$PROFILES"/*.mobileprovision; do
    [ -f "$file" ] || continue
    security cms -D -i "$file" > "$WORK/cached.plist" 2>/dev/null || continue
    case "$(profile_field "$WORK/cached.plist" Name)" in
      "iOS Team Provisioning Profile: $BUNDLE" | "iOS Team Provisioning Profile: $BUNDLE".*) mv "$file" "$WORK/profiles/" ;;
    esac
  done
}

restore_profiles() {
  local file
  for file in "$WORK/profiles"/*.mobileprovision; do
    if [ -f "$file" ]; then mv -n "$file" "$PROFILES/"; fi
  done
}

status() {
  if [ -f "$STATE" ]; then
    say "installed $(jq -r .installedAt "$STATE"), profile expires $(jq -r .profileExpires "$STATE")"
  else
    say "no install recorded"
  fi
  launchctl print "$DOMAIN/$LABEL" 2>/dev/null | grep -E '^\s+(state|runs|last exit code) =' | head -3 || say "$LABEL is not loaded"
}

run() {
  local force="${1:-}"
  if [ -f "$STATE" ] && [ "$force" != "--force" ]; then
    local expires due now
    expires=$(jq -r .profileExpires "$STATE")
    due=$(( $(date -j -u -f '%Y-%m-%dT%H:%M:%SZ' "$expires" +%s) - WINDOW_SECONDS ))
    now=$(date +%s)
    if [ "$now" -lt "$due" ]; then
      say "not due: the profile expires $expires; reinstalling starts $(date -r "$due" '+%Y-%m-%d %H:%M')"
      return 0
    fi
  fi

  local udid
  udid=$(phone)
  if [ -z "$udid" ] || ! xcrun devicectl --timeout 30 device info details --device "$udid" >/dev/null 2>&1; then
    notify "Can't reach your iPhone to reinstall Rhythm. Plug it into the mini or join the same Wi-Fi, unlocked."
    return 1
  fi

  say "phone reachable; building signed"
  (cd "$REPO" && xcodegen generate >/dev/null)
  set_aside_profiles
  if ! xcodebuild -project "$REPO/TokenWidget.xcodeproj" -scheme TokenWidget -destination "id=$udid" \
      -derivedDataPath "$DERIVED" -allowProvisioningUpdates build > "$LOG_DIR/reinstall-build.log" 2>&1; then
    restore_profiles
    notify "Rhythm's signed build failed; see $LOG_DIR/reinstall-build.log"
    return 1
  fi

  security cms -D -i "$APP/embedded.mobileprovision" > "$WORK/profile.plist" 2>/dev/null
  local expires before=""
  expires=$(profile_field "$WORK/profile.plist" ExpirationDate)
  [ -f "$STATE" ] && before=$(jq -r '.profileExpires // empty' "$STATE")
  if [ -n "$before" ] && [ -n "$expires" ] && [[ ! "$expires" > "$before" ]]; then
    notify "Rhythm's new signature still runs out $expires, as the last one did; installing it anyway"
  fi
  if ! codesign --verify --deep --strict "$APP" 2>/dev/null \
      || ! plutil -extract ProvisionedDevices json -o - "$WORK/profile.plist" | jq -e --arg u "$udid" 'index($u) != null' >/dev/null; then
    notify "Rhythm's build isn't signed for this iPhone; not installing it"
    return 1
  fi

  say "installing; the new profile expires $expires"
  if ! xcrun devicectl --timeout 300 device install app --device "$udid" "$APP" >/dev/null 2>&1; then
    notify "Installing Rhythm on your iPhone failed; is it unlocked?"
    return 1
  fi
  xcrun devicectl device info apps --device "$udid" --bundle-id "$BUNDLE" --json-output "$WORK/apps.json" >/dev/null 2>&1
  if ! jq -e --arg b "$BUNDLE" '[.result.apps[]? | select(.bundleIdentifier == $b)] | length > 0' "$WORK/apps.json" >/dev/null; then
    notify "Rhythm installed but the phone doesn't list it; check it by hand"
    return 1
  fi

  mkdir -p "$FOLDER"
  jq -n --arg at "$(date -u '+%Y-%m-%dT%H:%M:%SZ')" --arg exp "$expires" '{installedAt: $at, profileExpires: $exp}' > "$STATE.new"
  mv -f "$STATE.new" "$STATE"
  say "reinstalled; the profile now expires $expires"
}

install_job() {
  mkdir -p "$LOG_DIR" "$(dirname "$PLIST")"
  cat > "$PLIST.new" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>$LABEL</string>
  <key>ProgramArguments</key>
  <array><string>/bin/bash</string><string>$REPO/scripts/reinstall.sh</string><string>run</string></array>
  <key>EnvironmentVariables</key>
  <dict><key>PATH</key><string>/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin</string></dict>
  <key>StartInterval</key><integer>10800</integer>
  <key>ProcessType</key><string>Background</string>
  <key>StandardOutPath</key><string>$LOG_DIR/reinstall.log</string>
  <key>StandardErrorPath</key><string>$LOG_DIR/reinstall.log</string>
</dict>
</plist>
PLIST
  plutil -lint -s "$PLIST.new"
  mv -f "$PLIST.new" "$PLIST"
  launchctl bootout "$DOMAIN/$LABEL" 2>/dev/null || true
  for _ in $(seq 1 40); do launchctl print "$DOMAIN/$LABEL" >/dev/null 2>&1 || break; sleep 0.25; done
  launchctl bootstrap "$DOMAIN" "$PLIST"
  say "installed $LABEL: every 3 hours, it reinstalls only inside the last 2 days of the profile"
}

uninstall_job() {
  launchctl bootout "$DOMAIN/$LABEL" 2>/dev/null || true
  rm -f "$PLIST"
  say "removed $LABEL"
}

mkdir -p "$LOG_DIR"
case "${1:-run}" in
  run) run "${2:-}" ;;
  status) status ;;
  install-job) install_job ;;
  uninstall-job) uninstall_job ;;
  *) echo "usage: $0 [run [--force] | status | install-job | uninstall-job]" >&2; exit 1 ;;
esac
