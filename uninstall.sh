#!/bin/sh
# Removes CrossPresence and everything it created.
pkill -x CrossPresence 2>/dev/null && sleep 1
rm -rf "$HOME/Applications/CrossPresence.app" "/Applications/CrossPresence.app" "$HOME/Library/Application Support/CrossPresence" \
       "$HOME/Library/Caches/CrossPresence" "$HOME/Library/Caches/crossover-discord-presence"
rm -f "$HOME/Library/Logs/CrossPresence.log"
defaults delete local.crosspresence 2>/dev/null
echo "CrossPresence is uninstalled."
