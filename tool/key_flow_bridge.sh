#!/usr/bin/env bash
# Calls a running app's key_flow local bridge (KeyFlow.localBridge) from a
# shell, for an agent such as Claude Code or a person at a terminal.
#
# Usage:
#   key_flow_bridge.sh <bridge> <call> [json-args]
#   key_flow_bridge.sh <bridge> screenshot [out.png]
#
#   <bridge>  a bridge name (read from ~/.key_flow/bridges/<name>.json, or
#             $KEY_FLOW_BRIDGES/<name>.json) or the path of a bridge file
#             (a sandboxed macOS app writes it inside its container:
#             ~/Library/Containers/<bundle id>/Data/.key_flow/bridges/).
#   <call>    help, commands, tools, spots, screen, screenshot, act, run,
#             runTool, play, stop, record, note, recording, stopRecording.
#
# Examples:
#   key_flow_bridge.sh my_app help
#   key_flow_bridge.sh my_app run '{"id": "add"}'
#   key_flow_bridge.sh my_app act '{"label": "Name", "action": "setText", "text": "Milk"}'
#   key_flow_bridge.sh my_app play '{"script": {"steps": [{"do": "tap", "at": "add"}]}}'
#   key_flow_bridge.sh my_app screenshot /tmp/my_app.png
#
# Prints the answer's JSON; exits 1 with the bridge's error when the call
# failed (status other than 200).
set -euo pipefail

[ "$#" -ge 2 ] || { sed -n '2,23p' "$0" >&2; exit 2; }
bridge="$1"; call="$2"; args="${3:-}"

if [ -f "$bridge" ]; then
  file="$bridge"
else
  file="${KEY_FLOW_BRIDGES:-$HOME/.key_flow/bridges}/$bridge.json"
fi
[ -f "$file" ] || { echo "No bridge file at $file: is the app running with KeyFlow(localBridge: '$bridge')?" >&2; exit 1; }

# The file is key_flow's own, one "key": "value" per line.
field() { sed -n "s/^ *\"$1\": *\"\\(.*\\)\",\\{0,1\\}$/\\1/p" "$file"; }
url="$(field url)"; token="$(field token)"
[ -n "$url" ] && [ -n "$token" ] || { echo "No url or token in $file" >&2; exit 1; }
# An app that crashed or was killed leaves its file behind.
app_pid="$(sed -n 's/^ *"pid": *\([0-9]*\),\{0,1\}$/\1/p' "$file")"
if [ -n "$app_pid" ] && ! kill -0 "$app_pid" 2> /dev/null; then
  echo "The app that wrote $file (pid $app_pid) is not running: start it again" >&2
  exit 1
fi

if [ "$call" = screenshot ]; then
  out="${3:-./key_flow_screenshot.png}"
  status=$(curl -sS -o "$out" -w '%{http_code}' -X POST -H "Authorization: Bearer $token" "$url/screenshot")
  [ "$status" = 200 ] || { cat "$out" >&2; echo >&2; rm -f "$out"; exit 1; }
  echo "$out"
  exit 0
fi

body=$(mktemp)
trap 'rm -f "$body"' EXIT
status=$(curl -sS -o "$body" -w '%{http_code}' -X POST \
  -H "Authorization: Bearer $token" -H 'Content-Type: application/json' \
  ${args:+--data-binary "$args"} "$url/$call")
cat "$body"; echo
[ "$status" = 200 ] || exit 1
