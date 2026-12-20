#!/usr/bin/env bash
# Runs a Sightseer offline tool against the QuestieDB checkout in .sources/QuestieDB.
set -euo pipefail
dir="$(cd "$(dirname "$0")/.." && pwd)"
tool="${TOOL:-plan}"
cd "$dir/.sources/QuestieDB"
SIGHTSEER_DIR="$dir" exec lua "$dir/tools/$tool.lua" "$@"
