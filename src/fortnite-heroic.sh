#!/usr/bin/env bash
# Launch Fortnite through Heroic Games Launcher reliably.
# If Heroic is not running it is started first and the script waits for the
# initial library refresh to finish, which can otherwise cancel the first launch.
set -u

URL='heroic://launch?appName=Fortnite&runner=legendary'
HEROIC_RE='^/usr/lib/electron43/electron /usr/lib/heroic-games-launcher/app.asar'

# Do not start a second copy if the game is already running.
if pgrep -f 'FortniteClient-Win64-Shipping\.exe' >/dev/null 2>&1; then
  exit 0
fi

if ! pgrep -f "$HEROIC_RE" >/dev/null 2>&1; then
  setsid heroic >/dev/null 2>&1 < /dev/null &
  # Wait for the Heroic main process to start.
  for _ in $(seq 1 30); do
    sleep 1
    pgrep -f "$HEROIC_RE" >/dev/null 2>&1 && break
  done
  # Wait for the initial library refresh to finish.
  for _ in $(seq 1 30); do
    sleep 1
    pgrep -f 'legendary list --third-party' >/dev/null 2>&1 || break
  done
  sleep 2
fi

xdg-open "$URL" >/dev/null 2>&1
