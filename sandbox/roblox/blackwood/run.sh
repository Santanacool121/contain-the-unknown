#!/usr/bin/env bash
# Runs Blackwood sandbox scripts in the open Studio sandbox place: ./run.sh 01_terrain 02_lighting ...
here="$(cd "$(dirname "$0")" && pwd)"
repo="$(cd "$here/../../.." && pwd)"
for name in "$@"; do
  tmp="$(mktemp --suffix=.luau)"
  cat "$here/common.luau" "$here/$name.luau" > "$tmp"
  (cd "$repo" && python tools/studio_mcp.py luau "$(cygpath -w "$tmp")")
  rm -f "$tmp"
done
