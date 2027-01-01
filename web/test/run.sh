#!/bin/sh
# Runs the web logic tests. Give it a backup exported from the Mac app's sample data to also check that each app opens the other's files.
cd "$(dirname "$0")/../.." || exit 1
OUT="$(mktemp -d)/web-backup.json"
MAC_BACKUP="$1" WEB_OUT="$OUT" node --test web/test/core.test.mjs || exit 1
if [ -f "$OUT" ]; then (cd ResolveKit && RESOLVE_WEB_BACKUP="$OUT" swift test --filter opensAWebBackup); fi
