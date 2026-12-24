#!/usr/bin/env bash
# packages/moi_playback/check.sh -- build spec_playback and run it on Sona's
# test media, in moi's checkout. Nothing is heard and nothing is shown: the
# spec says quiet() first, which is mpv's ao=null, and MOI_MPV_QUIET=1 says
# it again.
#
#   packages/moi_playback/check.sh [directory of 0.m4a .. 4.mp4]
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
MEDIA="${1:-$HERE/../../../../upstream/examples/sona/tests/media}"
[ -f "$MEDIA/0.m4a" ] || { echo "check.sh: no media at $MEDIA" >&2; exit 1; }
MEDIA="$(cd "$MEDIA" && pwd)"
mkdir -p "$HERE/build"
cd "$HERE"
ae build spec_playback.ae --lib "$HERE/.." -o build/spec_playback
MOI_MPV_QUIET=1 "$HERE/build/spec_playback" "$MEDIA"

# over moi_mpv's stand-in, as a check has it: the check's own documents
DOCS="$(cd "$HERE/../../sona/documents" && pwd)"
ae build spec_stand_in.ae --lib "$HERE/.." -o build/spec_stand_in
MOI_MPV_LIB=/nonexistent/libmpv.dylib MOI_MPV_ONLY=1 "$HERE/build/spec_stand_in" "$DOCS"
