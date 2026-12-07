#!/bin/sh
# Copies Drop's icons from the Nidus Labs assets repo, where they're generated
# and listed (its icons.consumers.json; README "Where the icons go"). Runs that
# repo's `npm run icons:sync -- drop`, which also updates the website and studio
# copies. Usage: scripts/sync-icon.sh [path to the assets repo]
set -eu
ROOT=$(cd "$(dirname "$0")/.." && pwd)
ASSETS=${1:-"$ROOT/../assets"}
npm --prefix "$ASSETS" run --silent icons:sync -- drop
