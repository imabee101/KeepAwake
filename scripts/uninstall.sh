#!/usr/bin/env bash
# Reverses install.sh: clears disablesleep unconditionally (hard safety backstop),
# unloads and removes the LaunchAgent, and removes the sudoers rule. Run yourself in
# your own terminal — both steps below can prompt for your password.
set -euo pipefail

APP_NAME="KeepAwake"
BUNDLE_ID="com.imabee.keepawake"
APP_DST="/Applications/$APP_NAME.app"
LAUNCH_AGENT_PLIST="$HOME/Library/LaunchAgents/$BUNDLE_ID.plist"
SUDOERS_FILE="/etc/sudoers.d/$BUNDLE_ID"

echo "==> forcing disablesleep off (safety backstop, regardless of believed state)"
sudo /usr/bin/pmset -a disablesleep 0 || echo "warning: could not clear disablesleep — clear it manually with: sudo pmset -a disablesleep 0" >&2

echo "==> unloading LaunchAgent"
launchctl bootout "gui/$(id -u)/$BUNDLE_ID" >/dev/null 2>&1 || true
rm -f "$LAUNCH_AGENT_PLIST"

if [ -f "$SUDOERS_FILE" ]; then
  echo "==> removing sudoers rule (admin approval required)"
  osascript -e "do shell script \"rm -f '$SUDOERS_FILE'\" with administrator privileges with prompt \"KeepAwake is removing its sudoers rule.\""
fi

read -r -p "Remove $APP_DST too? [y/N] " REMOVE_APP
if [[ "$REMOVE_APP" =~ ^[Yy]$ ]]; then
  rm -rf "$APP_DST"
  echo "    removed $APP_DST"
else
  echo "    left $APP_DST in place"
fi

echo "==> done."
