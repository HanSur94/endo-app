#!/usr/bin/env bash
# Bring Sources/EndoApp/Resources/Localizable.xcstrings in step with the code.
#
# The Swift compiler writes the strings each file uses to *.stringsdata while it builds
# (SWIFT_EMIT_LOC_STRINGS in project.yml). This script builds the app, then lets Xcode's own
# `xcstringstool sync` add new keys to the catalog and mark keys the code no longer uses as stale.
#
# After it ran:
#   - a new key has no German yet        -> translate it in the catalog (l10n/README.md has the rules)
#   - a key is marked "stale"            -> delete it from the catalog
# `L10nCatalogTests` fails until both are done, so a missing translation cannot ship.
#
# Usage: scripts/l10n-sync.sh [simulator destination]
set -euo pipefail
cd "$(dirname "$0")/.."

DESTINATION="${1:-generic/platform=iOS Simulator}"
DERIVED="build/l10n-sync"
CATALOG="Sources/EndoApp/Resources/Localizable.xcstrings"

command -v xcodegen >/dev/null && xcodegen generate >/dev/null

xcodebuild build \
  -project EndoApp.xcodeproj -scheme EndoApp \
  -destination "$DESTINATION" \
  -derivedDataPath "$DERIVED" \
  CODE_SIGNING_ALLOWED=NO ONLY_ACTIVE_ARCH=YES >/dev/null

STRINGSDATA=()
while IFS= read -r file; do STRINGSDATA+=("$file"); done < <(
  find "$DERIVED/Build/Intermediates.noindex/EndoApp.build" -path '*EndoApp.build/Objects-normal/*' -name '*.stringsdata'
)
if [ "${#STRINGSDATA[@]}" -eq 0 ]; then
  echo "No .stringsdata found: is SWIFT_EMIT_LOC_STRINGS still YES in project.yml?" >&2
  exit 1
fi

xcrun xcstringstool sync "$CATALOG" --stringsdata "${STRINGSDATA[@]}"
echo "Synced $CATALOG from ${#STRINGSDATA[@]} source files."
git status --short -- "$CATALOG"
