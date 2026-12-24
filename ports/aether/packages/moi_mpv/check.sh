#!/usr/bin/env bash
# packages/moi_mpv/check.sh -- build spec_mpv and run it on Sona's test media,
# then once more as on a machine with no libmpv.
#
#   packages/moi_mpv/check.sh [directory of 0.m4a .. 4.mp4]
#
# The directory is $1, or $MOI_MPV_MEDIA, or moi's own in upstream/. Nothing
# is heard and nothing is shown: the spec opens the player quiet (ao=null)
# and takes the video as frames in memory, and MOI_MPV_QUIET=1 says so again.
#
# libmpv is not linked (no -lmpv): ae build compiles mpv_shim.c, which
# module.ae names with @source, and the shim finds the library when run. The
# directory pkg-config gives for it, where there is one, is compiled in as
# one more place to look.
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
MEDIA="${1:-${MOI_MPV_MEDIA:-$HERE/../../../../upstream/examples/sona/tests/media}}"
[ -f "$MEDIA/0.m4a" ] || { echo "check.sh: no media at $MEDIA" >&2; exit 1; }
MEDIA="$(cd "$MEDIA" && pwd)"

mkdir -p "$HERE/build"
LIBDIR="$(pkg-config --variable=libdir mpv 2>/dev/null || true)"
case "$LIBDIR" in *[!A-Za-z0-9/._+-]*) LIBDIR="" ;; esac
if [ -n "$LIBDIR" ]; then
    export AETHER_CFLAGS_EXTRA="${AETHER_CFLAGS_EXTRA:-} -DMOI_MPV_LIBDIR=$LIBDIR"
fi

cd "$HERE"
ae build spec_mpv.ae --lib "$HERE/.." -o build/spec_mpv

echo "== with libmpv"
MOI_MPV_QUIET=1 "$HERE/build/spec_mpv" "$MEDIA"

echo "== with no libmpv to be found"
MOI_MPV_QUIET=1 MOI_MPV_LIB=/nonexistent/libmpv.dylib MOI_MPV_ONLY=1 "$HERE/build/spec_mpv" "$MEDIA"

# the stand-in a check is given: no libmpv, the check's own documents
echo "== standing in"
DOCS="$(cd "$HERE/../../sona/documents" && pwd)"
ae build spec_stand_in.ae --lib "$HERE/.." -o build/spec_stand_in
MOI_MPV_LIB=/nonexistent/libmpv.dylib MOI_MPV_ONLY=1 "$HERE/build/spec_stand_in" "$DOCS"
