#!/bin/sh
# shot.sh <app> [step...] — the picture in a port's README.
#
# Runs the port that port.sh built, with no window (AETHER_UI_HEADLESS), asks
# aether-ui's driver for a screenshot and writes <app>/screenshot.png. The
# driver puts a red "Under Remote Control" banner above the app; it is cut
# off, so the picture is the app's own 360 by 616.
#
# A step is one of
#   X,Y        a click at that point of the app
#   wait       a second for the app to settle
#   open=PATH  the answer the next open dialog is given (save=, folder= too)
#
#   ports/aether/shot.sh minimal 180,342 180,342 180,342
#
# SHOT_PORT is the driver's port (9741). The cutting is by python3.
set -eu
HERE=$(cd "$(dirname "$0")" && pwd)
APP=${1:?usage: shot.sh <app> [step...]}
shift
PORT=${SHOT_PORT:-9741}
URL=http://127.0.0.1:$PORT
DIR=$HERE/$APP
[ -x "$DIR/build/$APP" ] || { echo "shot.sh: no $DIR/build/$APP: run port.sh $APP first" >&2; exit 1; }

cd "$DIR"
AETHER_UI_HEADLESS=1 AETHER_UI_TEST_PORT=$PORT "./build/$APP" >/dev/null 2>&1 &
PID=$!
trap 'kill $PID 2>/dev/null || true' EXIT

n=0
until curl -s -m 2 -o /dev/null "$URL/widgets"; do
    n=$((n + 1))
    [ $n -lt 50 ] || { echo "shot.sh: $APP did not answer on $PORT" >&2; exit 1; }
    sleep 0.2
done
sleep 2

for step in "$@"; do
    case $step in
    wait) sleep 1 ;;
    open=*|save=*|folder=*)
        curl -s -m 5 -o /dev/null -X POST "$URL/prompts/answer?kind=${step%%=*}&value=${step#*=}" ;;
    *,*)
        x=${step%,*}; y=${step#*,}
        curl -s -m 5 -o /dev/null -X POST "$URL/canvas/1/click?x=$x&y=$y"
        curl -s -m 5 -o /dev/null -X POST "$URL/canvas/1/release?x=$x&y=$y"
        sleep 0.5 ;;
    *) echo "shot.sh: not a step: $step" >&2; exit 1 ;;
    esac
done
sleep 1

OUT=$DIR/screenshot.png
curl -s -f -m 20 -o "$OUT" "$URL/screenshot"
python3 - "$OUT" 24 <<'PY'
# Cut the top rows off an 8-bit PNG that is not interlaced.
import struct, sys, zlib
path, cut = sys.argv[1], int(sys.argv[2])
data = open(path, "rb").read()
at, idat, head = 8, b"", None
while at < len(data):
    size, kind = struct.unpack(">I4s", data[at:at + 8])
    body = data[at + 8:at + 8 + size]
    if kind == b"IHDR": head = body
    if kind == b"IDAT": idat += body
    at += size + 12
w, h, depth, colour, _, _, lace = struct.unpack(">IIBBBBB", head)
assert depth == 8 and lace == 0 and colour in (2, 6)
n = 4 if colour == 6 else 3
raw, line, rows, prev = zlib.decompress(idat), w * n + 1, [], bytearray(w * n)
for y in range(h):
    f, row = raw[y * line], bytearray(raw[y * line + 1:(y + 1) * line])
    for i in range(len(row)):
        a = row[i - n] if i >= n else 0
        b = prev[i]
        c = prev[i - n] if i >= n else 0
        if f == 1: row[i] = (row[i] + a) & 255
        elif f == 2: row[i] = (row[i] + b) & 255
        elif f == 3: row[i] = (row[i] + (a + b) // 2) & 255
        elif f == 4:
            p = a + b - c
            pa, pb, pc = abs(p - a), abs(p - b), abs(p - c)
            row[i] = (row[i] + (a if pa <= pb and pa <= pc else b if pb <= pc else c)) & 255
    rows.append(row)
    prev = row
def chunk(kind, body):
    return struct.pack(">I", len(body)) + kind + body + struct.pack(">I", zlib.crc32(kind + body))
out = b"".join(b"\0" + bytes(r) for r in rows[cut:])
open(path, "wb").write(b"\x89PNG\r\n\x1a\n"
    + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h - cut, 8, colour, 0, 0, 0))
    + chunk(b"IDAT", zlib.compress(out, 9)) + chunk(b"IEND", b""))
PY
echo "$OUT"
