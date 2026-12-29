#!/bin/sh
# Fails when the generated design tokens were edited by hand. The file's tokens-stamp line holds
# a hash of the rest of the file, so this needs nothing else. Change a value in the studio's
# assets repo (tokens.json) and copy the file again.
# Usage: scripts/check-tokens.sh
set -eu
FILE="$(dirname "$0")/../Sources/DropApp/Theme/ThemeTokens.swift"
STAMP='tokens-stamp: source=[0-9a-f]\{12\} body=[0-9a-f]\{12\}'
[ "$(grep -c "$STAMP" "$FILE")" = 1 ] || { echo "$FILE: needs exactly one tokens-stamp line" >&2; exit 1; }
WANT=$(sed -n 's/.*tokens-stamp: .* body=\([0-9a-f]\{12\}\).*/\1/p' "$FILE")
HAVE=$(grep -v "$STAMP" "$FILE" | shasum -a 256 | cut -c1-12)
[ "$HAVE" = "$WANT" ] || { echo "$FILE was edited by hand: it no longer matches its stamp" >&2; exit 1; }
