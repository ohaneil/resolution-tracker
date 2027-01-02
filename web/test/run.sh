#!/bin/sh
# Runs the web logic tests. On a Mac with Xcode it also checks that each app opens the other's backups.
cd "$(dirname "$0")/../.." || exit 1
if ! command -v swift >/dev/null; then exec node --test web/test/core.test.mjs; fi
DIR="$(mktemp -d)"
(cd ResolveKit && RESOLVE_MAC_BACKUP="$DIR/mac.json" swift test --filter writesABackupForTheWeb) || exit 1
MAC_BACKUP="$DIR/mac.json" WEB_OUT="$DIR/web.json" node --test web/test/core.test.mjs || exit 1
(cd ResolveKit && RESOLVE_WEB_BACKUP="$DIR/web.json" swift test --filter opensAWebBackup)
