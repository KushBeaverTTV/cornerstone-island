#!/bin/bash
# Launches the built app with sample content and saves a screenshot of each state to dist/shots.
set -uo pipefail
cd "$(dirname "$0")"
BIN="dist/Cornerstone Island.app/Contents/MacOS/CornerstoneIsland"
CLI="dist/Cornerstone Island.app/Contents/MacOS/cornerstone-island"
mkdir -p dist/shots
export CORNERSTONE_ISLAND_HOME="$PWD/dist/demo"
shot() { # name, args...
  local name=$1; shift
  rm -rf "$CORNERSTONE_ISLAND_HOME"; mkdir -p "$CORNERSTONE_ISLAND_HOME"
  "$BIN" "$@" >dist/shots/$name.log 2>&1 &
  local pid=$!
  sleep 6
  screencapture -x dist/shots/$name.png
  echo "$name: state $("$CLI" state 2>&1 | cut -c1-200)"
  kill -0 $pid 2>/dev/null && echo "$name: running" || { echo "$name: CRASHED"; tail -20 dist/shots/$name.log; }
  kill $pid 2>/dev/null; wait $pid 2>/dev/null
}
shot idle
shot two --demo two
shot toast --demo toast
shot volume --demo volume
shot activity --demo activity
shot home --demo home
shot media --demo media
shot jarvis --demo jarvis
shot clock --demo timer --demo home
shot calendar --demo calendar
shot outputs --demo outputs
shot system --set background=system --demo media
shot menubar --set style=menubar --demo two --demo home
shot menubar-jarvis --set style=menubar --demo jarvis
shot settings-general --settings general
shot settings-island --settings island
shot settings-jarvis --settings jarvis
shot settings-scripting --settings scripting
# The command line tool against a running island.
rm -rf "$CORNERSTONE_ISLAND_HOME"; mkdir -p "$CORNERSTONE_ISLAND_HOME"
"$BIN" >dist/shots/cli.log 2>&1 & pid=$!
sleep 4
for c in 'toast "Build finished" "0 errors" checkmark.circle.fill green' 'activity build {"title":"Building","progress":0.4}' 'timer 25m Focus' 'timer nonsense' 'stopwatch start' 'set style sideways' 'get style' 'bogus' 'state' 'endActivity build Done' 'jarvis ask hello' 'state'; do
  eval "set -- $c"; echo "\$ cornerstone-island $c"; "$CLI" "$@"; echo "  exit $?"
done
sleep 3; "$CLI" state; screencapture -x dist/shots/cli.png
"$CLI" quit; sleep 1; kill -0 $pid 2>/dev/null && echo "quit: STILL RUNNING" || echo "quit: exited"
"$CLI" state; echo "  exit $? (expected 1, not running)"
ls -la dist/shots
