#!/usr/bin/env bash
# packages/moi_settings/check.sh -- build spec_settings and run it in a new,
# empty directory.
#
#   packages/moi_settings/check.sh [directory to make that one in]
#
# The directory is $1, or $MOI_SETTINGS_TMP, or $TMPDIR, or /tmp. Nothing is
# read or written anywhere else: not the user's preferences. What the spec
# leaves is kept, and the last line says where: its cross/N/settings.scm and
# settings.scm.prev are there to be compared, byte for byte, with what moi's
# own (moi-settings store) writes for the same values in moi's Chez.
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BASE="${1:-${MOI_SETTINGS_TMP:-${TMPDIR:-/tmp}}}"
mkdir -p "$BASE" "$HERE/build"
WORK="$(mktemp -d "${BASE%/}/moi-settings-spec.XXXXXX")"

cd "$HERE"
ae build spec_settings.ae --lib "$HERE/.." -o build/spec_settings
"$HERE/build/spec_settings" "$WORK"
echo "check.sh: files kept in $WORK"
