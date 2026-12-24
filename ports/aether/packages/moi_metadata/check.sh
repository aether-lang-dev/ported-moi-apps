#!/usr/bin/env bash
# packages/moi_metadata/check.sh -- build spec_metadata and run it on Sona's
# test media.
#
#   packages/moi_metadata/check.sh [directory of 0.m4a .. 5.mp4]
#
# The directory is $1, or $MOI_METADATA_MEDIA, or moi's own in upstream/.
# Nothing is played and nothing is shown: the files are only read.
#
# ae build compiles the native code module.ae names with @source and links
# what it names with @link (macOS) or @pkg_config (Linux, where MediaInfo's
# and GdkPixbuf's development packages must be installed).
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
MEDIA="${1:-${MOI_METADATA_MEDIA:-$HERE/../../../../upstream/examples/sona/tests/media}}"
[ -f "$MEDIA/0.m4a" ] || { echo "check.sh: no media at $MEDIA" >&2; exit 1; }
MEDIA="$(cd "$MEDIA" && pwd)"

mkdir -p "$HERE/build"
cd "$HERE"
ae build spec_metadata.ae --lib "$HERE/.." -o build/spec_metadata

# moi's own probe file for this package, the one media file here with a
# cover in it
PROBE="$HERE/../../../../upstream/tests/services/cover.mp3"
if [ -f "$PROBE" ]; then
    "$HERE/build/spec_metadata" "$MEDIA" "$HERE/check.sh" "$(cd "$(dirname "$PROBE")" && pwd)/cover.mp3"
else
    "$HERE/build/spec_metadata" "$MEDIA" "$HERE/check.sh"
fi

# the stand-in a check is given: names and whether a file is there, no more
DOCS="$(cd "$HERE/../../sona/documents" && pwd)"
ae build spec_stand_in.ae --lib "$HERE/.." -o build/spec_stand_in
"$HERE/build/spec_stand_in" "$MEDIA" "$DOCS"
