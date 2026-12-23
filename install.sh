#!/bin/sh
# Builds CrossPresence.app and installs it in ~/Applications. Safe to run again to update.
set -e
cd "$(dirname "$0")"
sh app/build.sh

APP="$HOME/Applications/CrossPresence.app"
pkill -x CrossPresence 2>/dev/null && sleep 1 || true
mkdir -p "$HOME/Applications"
rm -rf "$APP"
cp -R build/CrossPresence.app "$APP"
open "$APP"
echo "CrossPresence is installed in ~/Applications and running in the menu bar."
