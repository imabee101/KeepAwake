#!/usr/bin/env bash
# Installs KeepAwake.app to /Applications, registers its LaunchAgent (loaded but not
# yet set to run at every login — toggle that from the app's tray menu), and installs
# a sudoers rule scoped to exactly two commands: `pmset -a disablesleep 1` and `... 0`.
# That sudoers step needs a one-time admin authentication (Touch ID/password) via a
# native macOS dialog. Run this yourself in your own terminal, not headlessly.
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

APP_NAME="KeepAwake"
BUNDLE_ID="com.imabee.keepawake"
APP_SRC="$ROOT_DIR/$APP_NAME.app"
APP_DST="/Applications/$APP_NAME.app"
LAUNCH_AGENT_DIR="$HOME/Library/LaunchAgents"
LAUNCH_AGENT_PLIST="$LAUNCH_AGENT_DIR/$BUNDLE_ID.plist"
LOG_DIR="$HOME/Library/Logs/$APP_NAME"
SUDOERS_FILE="/etc/sudoers.d/$BUNDLE_ID"

if [ ! -d "$APP_SRC" ]; then
  echo "error: $APP_SRC not found — run scripts/build.sh first" >&2
  exit 1
fi

echo "==> installing $APP_NAME.app to /Applications"
rm -rf "$APP_DST"
cp -R "$APP_SRC" "$APP_DST"

echo "==> writing LaunchAgent"
mkdir -p "$LAUNCH_AGENT_DIR" "$LOG_DIR"
cat > "$LAUNCH_AGENT_PLIST" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>$BUNDLE_ID</string>
    <key>ProgramArguments</key>
    <array>
        <string>$APP_DST/Contents/MacOS/$APP_NAME</string>
    </array>
    <key>RunAtLoad</key>
    <true/>
    <key>KeepAlive</key>
    <dict>
        <key>SuccessfulExit</key>
        <false/>
    </dict>
    <key>ProcessType</key>
    <string>Interactive</string>
    <key>StandardOutPath</key>
    <string>$LOG_DIR/out.log</string>
    <key>StandardErrorPath</key>
    <string>$LOG_DIR/err.log</string>
</dict>
</plist>
PLIST

echo "==> loading LaunchAgent (this also starts KeepAwake now)"
launchctl bootout "gui/$(id -u)/$BUNDLE_ID" >/dev/null 2>&1 || true
launchctl bootstrap "gui/$(id -u)" "$LAUNCH_AGENT_PLIST"

echo "==> installing sudoers rule for passwordless 'pmset -a disablesleep' (admin approval required once)"
SUDOERS_LINE="$(id -un) ALL=(root) NOPASSWD: /usr/bin/pmset -a disablesleep 1, /usr/bin/pmset -a disablesleep 0"
TMP_SUDOERS="$(mktemp)"
echo "$SUDOERS_LINE" > "$TMP_SUDOERS"

if ! visudo -cf "$TMP_SUDOERS"; then
  echo "error: generated sudoers file failed validation, aborting" >&2
  rm -f "$TMP_SUDOERS"
  exit 1
fi

osascript <<OSA
do shell script "cp '$TMP_SUDOERS' '$SUDOERS_FILE' && chown root:wheel '$SUDOERS_FILE' && chmod 0440 '$SUDOERS_FILE'" with administrator privileges with prompt "KeepAwake needs one-time admin approval so it can silently run only 'pmset -a disablesleep 1|0' — nothing else."
OSA

rm -f "$TMP_SUDOERS"

echo "==> verifying passwordless pmset works"
if sudo -n /usr/bin/pmset -a disablesleep 0 >/dev/null 2>&1; then
  echo "    ok"
else
  echo "    warning: 'sudo -n pmset -a disablesleep 0' failed — sudoers rule may not have installed correctly" >&2
fi

echo "==> done. $APP_NAME is installed and running now."
echo "    Open its tray icon (moon/bolt/cup symbol) and check 'Launch at Login' to start it automatically."
