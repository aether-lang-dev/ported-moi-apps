#!/usr/bin/env bash
# ./port.sh -- translate a moi app to Aether + aether-ui, patch,
# build and hold it to moi's own. Run it again whenever his app changes.
#
#   ./port.sh [app]          # default: minimal
#   AETHER_UI_ROOT=/path/to/aether-ui ./port.sh signals
#   ./port.sh --skipTests sona   # translate and build only: no check against moi
#   ./port.sh --pin          # the Aether, aether-ui and moi here are the ones to build with
#   MOI_ROOT=/path/to/moi ./port.sh tasks
#
# moi itself is not in this branch. It is looked for at MOI_ROOT, or in
# upstream/ here, which is made the first time as a worktree of
# this repository's upstream branch, his as he has it. The translator and the
# ports are linked into that checkout while this runs, because his tools
# work from the root of his tree.
#
# Steps, each of which stops the run if it fails:
#   1. moi's pinned Chez, built by his own ./moi if it is not there;
#   2. the theme, read out of moi: moi_theme.ae;
#   3. tools/aether.ss, run in that Chez, writes the .ae from his .moi. The
#      packages his project pins are fetched first, by his ./moi deps;
#   4. fixups.patch, applied: a hunk that no longer applies means he has
#      changed what it patches;
#   5. nothing left untranslated;
#   6. the app built with aether-ui's build.sh, into <app>/build/;
#   7. moi's own tests of the app, those that are in Aether too, <app>/tests/;
#   8. the port's view as it lays it out, line for line what moi's own
#      tree gives for the same window: the app, built by moi into its own
#      host with tools/aether/oracle.sls in place of its (view/run ...),
#      and run there. That needs cmake and ninja, as any moi build does.
#      Where the port has fixtures/, each side reads and writes a copy of
#      its own of them, and the two are the same after every step. An app
#      that keeps its own files is told by the variable port.inc names,
#      (data "DAYBREAK_DATA"), that they are kept there. (from "fixtures-x"
#      "step" ...) is a run of its own, that starts with the files in that
#      directory of the port's; and an app with data is started once more
#      on what the last step of each run left.
#      An app that keeps its files in the user's preferences directory, as
#      Folio does, is told a name to keep them by, (store "FOLIO_STORE"),
#      and each side a home of its own for the run, so that nothing of the
#      user's is touched: CFFIXED_USER_HOME, which CoreFoundation and so
#      SDL take for the home on macOS, and XDG_DATA_HOME elsewhere. Its
#      fixtures go where the app keeps its files, and one named x.db.sql
#      is made the SQLite file x.db by the sqlite3 command.
#      An app that keeps them by a name of its own, whatever it is told, says
#      it: (kept "Camera").
#      An SQLite file is not compared byte for byte, since SQLite writes
#      its own version in it: what is in it is, as sqlite3's .dump says it,
#      with the version of its schema.
#      What the app writes in the host's log (moi/log-line) is compared too,
#      and what it puts on the clipboard.
#      The window is 360 by 640, or what port.inc says, (size 1040 762), and
#      both sides are told: MOI_ORACLE_SIZE. (shared "examples/sona/tests/media")
#      is a directory of moi's that both sides read where it is, MOI_SHARED,
#      and a step names a file of it *name. (documents "documents") is a
#      directory of the port's whose files are put where a dialog's answers
#      are looked for, MOI_FILES; and since an app may keep the path of one,
#      each side is then run in the same place, one after the other, its
#      files moved there for the run and back after it. http/ in the port is
#      what the network answers, MOI_HTTP (tools/aether/http.sls). A file
#      named env in a fixtures directory is lines NAME=value that both sides
#      are run with, for that run: another size, another platform.
#      (settled) has the work each step sets going finish before the next
#      step, on both sides (MOI_SETTLE): which of two saves in one lane is
#      done, when the second is asked for before the first has begun, is
#      otherwise a matter of how fast the workers were.
#
# pins names the Aether and aether-ui the ports were last
# built and checked with. Another is used, and said: the check is what
# says whether it will do.
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$HERE"
ROOT="${MOI_ROOT:-$REPO/upstream}"
SKIP_TESTS=
if [ "${1:-}" = "--skipTests" ]; then SKIP_TESTS=1; shift; fi
APP="${1:-minimal}"
[ "${2:-}" != "--skipTests" ] || SKIP_TESTS=1
PORT="$HERE/$APP"
UI_ROOT="${AETHER_UI_ROOT:-$HOME/scm/aether-ui}"

if [ ! -f "$ROOT/scheme/moi/view.sls" ]; then
    [ -z "${MOI_ROOT:-}" ] || { echo "port.sh: no moi at MOI_ROOT ($ROOT)" >&2; exit 1; }
    echo "port.sh: checking out moi (this repository's upstream branch) at $ROOT" >&2
    git -C "$REPO" rev-parse --verify -q refs/heads/upstream >/dev/null || git -C "$REPO" fetch -q origin upstream:upstream
    git -C "$REPO" worktree add -q "$ROOT" upstream
fi
ROOT="$(cd "$ROOT" && pwd)"
# his tools work from his root: the translator and the ports are found there
mkdir -p "$ROOT/tools"
ln -sfn "$REPO/tools/aether.ss" "$ROOT/tools/aether.ss"
ln -sfn "$REPO/tools/aether" "$ROOT/tools/aether"
# the translator knows this directory as ports/aether, from when it was
# one inside his tree
mkdir -p "$ROOT/ports"
ln -sfn "$REPO" "$ROOT/ports/aether"
# and taken away again, so that nothing of ours is left in his checkout
trap 'rm -f "$ROOT/tools/aether.ss" "$ROOT/tools/aether" "$ROOT/ports/aether"; rmdir "$ROOT/ports" 2>/dev/null || true' EXIT

AE_NOW="$(ae --version 2>/dev/null | sed -n '1s/^ae \([^ ]*\).*/\1/p')"
UI_NOW="$(git -C "$UI_ROOT" rev-parse --short=8 HEAD 2>/dev/null || true)"
# a copy of one commit, with no git of its own, says which in .commit
[ ! -f "$UI_ROOT/.commit" ] || UI_NOW="$(cat "$UI_ROOT/.commit")"
MOI_NOW="$(git -C "$ROOT" rev-parse --short=7 HEAD 2>/dev/null || true)"
if [ "$APP" = "--pin" ]; then
    printf 'aether %s\naether-ui %s\nmoi %s\n' "$AE_NOW" "$UI_NOW" "$MOI_NOW" > "$HERE/pins"
    cat "$HERE/pins"; exit 0
fi
[ "$(sed -n 's/^aether //p' "$HERE/pins")" = "$AE_NOW" ] ||
    echo "port.sh: note: Aether here is $AE_NOW, the ports were last checked with $(sed -n 's/^aether //p' "$HERE/pins")" >&2
[ "$(sed -n 's/^aether-ui //p' "$HERE/pins")" = "$UI_NOW" ] ||
    echo "port.sh: note: aether-ui here is $UI_NOW, the ports were last checked with $(sed -n 's/^aether-ui //p' "$HERE/pins")" >&2

[ "$(sed -n 's/^moi //p' "$HERE/pins")" = "$MOI_NOW" ] ||
    echo "port.sh: note: moi here is $MOI_NOW, the ports were last checked with $(sed -n 's/^moi //p' "$HERE/pins")" >&2

[ -f "$PORT/port.inc" ] || { echo "port.sh: no port $APP ($PORT/port.inc)" >&2; exit 1; }
[ -f "$UI_ROOT/ui/module.ae" ] || {
    echo "port.sh: aether-ui not found at $UI_ROOT; set AETHER_UI_ROOT" >&2; exit 1; }

# 1. his Chez
export MOI_SDK="${MOI_SDK:-$HOME/.moi/sdk}"
case "$(uname -s)-$(uname -m)" in
    Linux-x86_64) MACHINE=ta6le ;;
    Darwin-arm64) MACHINE=tarm64osx ;;
    Darwin-x86_64) MACHINE=ta6osx ;;
    *) echo "port.sh: moi's Chez runs on Linux x64 and macOS" >&2; exit 1 ;;
esac
CHEZ="$MOI_SDK/csv10.4.1/$MACHINE"
[ -x "$CHEZ/bin/$MACHINE/scheme" ] || (cd "$ROOT" && ./moi --help >/dev/null)
translator() { (cd "$ROOT" && SCHEMEHEAPDIRS="$CHEZ/boot/$MACHINE" "$CHEZ/bin/$MACHINE/scheme" --script tools/aether.ss "$@"); }

# 2. theme
translator --theme

# 3. translate. moi fetches the packages his project pins, if it has any, and
# checks them against the sums it gives
PROJECT="$ROOT/$(dirname "$(sed -n 's/^(source "\([^"]*\)")$/\1/p' "$PORT/port.inc")")"
if grep -q '"sha256"' "$PROJECT/moi.json" 2>/dev/null; then
    (cd "$ROOT" && ./moi deps "$PROJECT" >/dev/null) || { echo "port.sh: moi did not fetch the packages of $PROJECT" >&2; exit 1; }
fi
translator "ports/aether/$APP"
MODULE="$(sed -n 's/^(module "\([^"]*\)")$/\1/p' "$PORT/port.inc")"
ln -sf ../moi_ui.ae ../moi_theme.ae "$PORT/"
NATIVE=""
# the packages here that the port imports
for PACKAGE in $(sed -n 's/^import \(moi_[a-z0-9]*\)$/\1/p' "$PORT/$MODULE.ae" | sort -u); do
    ln -sfn "../packages/$PACKAGE" "$PORT/$PACKAGE"
    # and a package another is over is looked for beside that one too
    for OTHER in $(sed -n 's/^import \(moi_[a-z0-9]*\)$/\1/p' "$HERE/packages/$PACKAGE/module.ae"); do
        [ "$OTHER" = moi_ui ] || [ ! -d "$HERE/packages/$OTHER" ] || ln -sfn "../$OTHER" "$HERE/packages/$PACKAGE/$OTHER"
    done
    # the C a package says is its own (@source, @cflags, @link in its
    # module.ae, those of this platform): aether-ui's build.sh compiles the
    # program's C and its own, so a package's is compiled here and handed to
    # it with what it links
    case "$(uname -s)" in Darwin) OTHERS=linux ;; *) OTHERS=macos ;; esac
    FLAGS="$(awk -v skip="$OTHERS" '/target.platform == "/ { on = index($0, "\"" skip "\"") == 0; next } /^}/ { on = 1; next } on && /@cflags\("/ { sub(/.*@cflags\("/, ""); sub(/"\).*/, ""); print } BEGIN { on = 1 }' "$HERE/packages/$PACKAGE/module.ae" | tr '\n' ' ')"
    for SOURCE in $(awk -v skip="$OTHERS" '/target.platform == "/ { on = index($0, "\"" skip "\"") == 0; next } /^}/ { on = 1; next } on && /@source\("/ { sub(/.*@source\("/, ""); sub(/"\).*/, ""); print } BEGIN { on = 1 }' "$HERE/packages/$PACKAGE/module.ae"); do
        mkdir -p "$PORT/build/obj"
        OBJECT="$PORT/build/obj/$PACKAGE-$(basename "${SOURCE%.*}").o"
        # shellcheck disable=SC2046,SC2086
        cc -c -O1 $FLAGS $(ae cflags 2>/dev/null | tr ' ' '\n' | awk 'p{print;p=0;next} /^-idirafter$/{print;p=1;next} /^-I/{print}' | tr '\n' ' ') "$HERE/packages/$PACKAGE/$SOURCE" -o "$OBJECT" || {
            echo "port.sh: $PACKAGE's $SOURCE did not compile" >&2; exit 1; }
        NATIVE="$NATIVE $OBJECT"
    done
    NATIVE="$NATIVE $(awk -v skip="$OTHERS" '/target.platform == "/ { on = index($0, "\"" skip "\"") == 0; next } /^}/ { on = 1; next } on && /@link\("/ { sub(/.*@link\("/, ""); sub(/"\).*/, ""); print } BEGIN { on = 1 }' "$HERE/packages/$PACKAGE/module.ae" | tr '\n' ' ')"
done

# 4. fixups
if [ -s "$PORT/fixups.patch" ]; then
    (cd "$PORT" && patch -p1 --forward --no-backup-if-mismatch -r - < fixups.patch) || {
        echo "port.sh: fixups.patch no longer applies: he changed what it patches" >&2; exit 1; }
fi

# 5. nothing untranslated
if grep -n 'untranslated:' "$PORT/$MODULE.ae"; then
    echo "port.sh: forms left untranslated (above): teach tools/aether.ss, or patch them" >&2; exit 1
fi

# 6. build, with the AetherUIDriver: the drive scripts play the app through it.
# Not optimised, which is quickest to build; AETHER_UI_OPT=-O2 says otherwise
# A package that makes elements imports moi_ui, which is beside the port and
# not beside the package, so the port's directory is named as one to look in
export AETHER_LIB_DIR="$PORT${AETHER_LIB_DIR:+:$AETHER_LIB_DIR}"
mkdir -p "$PORT/build"
(cd "$UI_ROOT" && AETHER_UI_OPT="${AETHER_UI_OPT:--O0}$NATIVE" AETHER_UI_WITH_DRIVER=1 ./build.sh "$PORT/$MODULE.ae" "$APP-moi-port" >/dev/null 2>&1) || {
    (cd "$UI_ROOT" && AETHER_UI_OPT="${AETHER_UI_OPT:--O0}$NATIVE" AETHER_UI_WITH_DRIVER=1 ./build.sh "$PORT/$MODULE.ae" "$APP-moi-port" 2>&1 | grep -v '^hint:' | grep -B2 -A6 'error' >&2) || true
    echo "port.sh: the build failed" >&2; exit 1; }
# a new file, not the old one written over: macOS kills a binary rewritten in place
rm -f "$PORT/build/$APP"
cp "$UI_ROOT/build/$APP-moi-port" "$PORT/build/$APP"
rm -f "$UI_ROOT/build/$APP-moi-port" "$UI_ROOT/build/$APP-moi-port.c"
echo "port.sh: built $PORT/build/$APP"
if [ -n "$SKIP_TESTS" ]; then
    echo "port.sh: $APP built and NOT checked against moi (--skipTests)"
    exit 0
fi

# 7. moi's own tests of the app, those that are in Aether too: tests/*.ae, each
# a program that imports the app. Nothing of the user's is in reach of one.
SUITES=0
for SUITE in "$PORT"/tests/*.ae; do
    [ -f "$SUITE" ] || continue
    NAME="$(basename "$SUITE" .ae)"
    BUILT="$APP-moi-test-$NAME"
    (cd "$UI_ROOT" && AETHER_UI_OPT="${AETHER_UI_OPT:--O0}$NATIVE" ./build.sh "$SUITE" "$BUILT" > "$PORT/build/test-$NAME.log" 2>&1) || {
        grep -v '^hint:' "$PORT/build/test-$NAME.log" | grep -B2 -A6 'error' >&2 || true
        echo "port.sh: tests/$NAME.ae did not build" >&2; exit 1; }
    mv -f "$UI_ROOT/build/$BUILT" "$PORT/build/test-$NAME"
    rm -f "$UI_ROOT/build/$BUILT.c"
    HOME_OF_TEST="$(mktemp -d)"
    (cd "$HOME_OF_TEST" && env AETHER_UI_HEADLESS=1 CFFIXED_USER_HOME="$HOME_OF_TEST" XDG_DATA_HOME="$HOME_OF_TEST" "$PORT/build/test-$NAME" > "$PORT/build/test-$NAME.out" 2>&1) || {
        cat "$PORT/build/test-$NAME.out" >&2
        rm -rf "$HOME_OF_TEST"
        echo "port.sh: tests/$NAME.ae failed" >&2; exit 1; }
    rm -rf "$HOME_OF_TEST"
    echo "port.sh: tests/$NAME.ae:$(grep ' passing' "$PORT/build/test-$NAME.out")"
    SUITES=$((SUITES + 1))
done

# 8. his layout, and the port's: as the app opens, and after the taps
# port.inc names, his update given his button's message and the port's its
TAPS="$(sed -n 's/^(taps\(.*\))$/\1/p' "$PORT/port.inc" | tr -d '"')"
translator --oracle "ports/aether/$APP"
case "$(uname -s)" in Darwin) HOST=macos ;; *) HOST=linux ;; esac
command -v cmake >/dev/null && command -v ninja >/dev/null || {
    echo "port.sh: moi builds its host with cmake and ninja: install them" >&2; exit 1; }
(cd "$ROOT" && ./moi build "$PORT/build/oracle/main.moi" --target "$HOST" > "$PORT/build/oracle.log" 2>&1) || {
    tail -20 "$PORT/build/oracle.log" >&2; echo "port.sh: moi did not build the app for the comparison" >&2; exit 1; }
# one time for both, 2024-03-20 12:00 UTC, which is the first of a Jalali year
export MOI_CLOCK=1710936000
FILES="$PORT/build/files"
DATA="$(sed -n 's/^(data "\([A-Z_]*\)")$/\1/p' "$PORT/port.inc")"
# an app that keeps its files in the preferences directory: the name it is
# told to keep them by, and where under a home SDL then has them
STORE="$(sed -n 's/^(store "\([A-Z_]*\)")$/\1/p' "$PORT/port.inc")"
# (kept "Camera"): the name an app keeps its files by where it has one of its
# own and is told none, which is where its fixtures go
KEPT_AS="$(sed -n 's/^(kept "\([A-Za-z0-9_-]*\)")$/\1/p' "$PORT/port.inc")"
case "$(uname -s)" in Darwin) KEPT="Library/Application Support/moi/${KEPT_AS:-check}" ;; *) KEPT="share/moi/${KEPT_AS:-check}" ;; esac
[ -z "$STORE" ] || command -v sqlite3 >/dev/null || { echo "port.sh: what is in an SQLite file is compared by the sqlite3 command: install it" >&2; exit 1; }
SIZE="$(sed -n 's/^(size \([0-9]*\) \([0-9]*\))$/\1 \2/p' "$PORT/port.inc")"
SHARED="$(sed -n 's/^(shared "\([^"]*\)")$/\1/p' "$PORT/port.inc")"
DOCUMENTS="$(sed -n 's/^(documents "\([^"]*\)")$/\1/p' "$PORT/port.inc")"
[ -z "$DOCUMENTS" ] || [ -d "$PORT/$DOCUMENTS" ] || { echo "port.sh: no $PORT/$DOCUMENTS" >&2; exit 1; }
[ ! -d "$PORT/http" ] || export MOI_HTTP="$PORT/http"
[ -z "$SHARED" ] || export MOI_SHARED="$ROOT/$SHARED"
export MOI_ORACLE_SIZE="${SIZE:-360 640}"
# (settled): the work a step sets going is let finish before the next step, on both sides
! grep -q '^(settled)$' "$PORT/port.inc" || export MOI_SETTLE=1
FIXTURES="fixtures"
# where a side's files are while it runs: its own directory, or with
# documents the one place both are run in, turn about
at() { if [ -n "$DOCUMENTS" ]; then printf '%s' "$FILES/run"; else printf '%s' "$FILES/$1"; fi; }
enter() { [ -z "$DOCUMENTS" ] || mv "$FILES/$1" "$FILES/run"; }
leave() { [ -z "$DOCUMENTS" ] || mv "$FILES/run" "$FILES/$1"; }
check() {
    rm -rf "$FILES"
    for SIDE in moi port; do
        mkdir -p "$FILES/$SIDE"
        [ -z "$DOCUMENTS" ] || cp -R "$PORT/$DOCUMENTS/." "$FILES/$SIDE/"
        if [ -n "$STORE" ]; then
            if [ -d "$PORT/$FIXTURES" ]; then
                mkdir -p "$FILES/$SIDE/$KEPT"
                cp -R "$PORT/$FIXTURES/." "$FILES/$SIDE/$KEPT/"
                rm -f "$FILES/$SIDE/$KEPT/env"
                find "$FILES/$SIDE/$KEPT" -name '*.db.sql' | while IFS= read -r SQL; do
                    sqlite3 "${SQL%.sql}" < "$SQL" || { echo "port.sh: sqlite3 did not make ${SQL%.sql}" >&2; exit 1; }
                    rm -f "$SQL"
                done
            fi
        elif [ -d "$PORT/$FIXTURES" ]; then cp -R "$PORT/$FIXTURES/." "$FILES/$SIDE/"; rm -f "$FILES/$SIDE/env"; fi
    done
    compare "$@"
}
# on the files as they are
compare() {
    # his host opens no window for --smoke, and SDL's dummy driver shows none
    # that the app opens; nor is any sound heard from its dummy one; and no
    # camera is found by its dummy one, were his camera's code to be reached,
    # which the check's stand-in for it sees that it is not (tools/aether/camera.sls)
    # what the fixtures' env says, for this run, to both
    local SET=() LINE AT OK
    if [ -f "$PORT/$FIXTURES/env" ]; then
        while IFS= read -r LINE || [ -n "$LINE" ]; do
            case "$LINE" in [A-Z]*=*) SET+=("$LINE") ;; esac
        done < "$PORT/$FIXTURES/env"
    fi
    enter moi; AT="$(at moi)"; OK=1
    (cd "$ROOT/build/$HOST/native" && env ${DATA:+"$DATA=$AT"} ${STORE:+"$STORE=check"} ${STORE:+"CFFIXED_USER_HOME=$AT"} ${STORE:+"XDG_DATA_HOME=$AT/share"} SDL_VIDEO_DRIVER=dummy SDL_AUDIO_DRIVER=dummy SDL_CAMERA_DRIVER=dummy MOI_FILES="$AT" ${SET[@]+"${SET[@]}"} MOI_ORACLE_STEPS="$*" ./moi --smoke 2>"$PORT/build/moi.err") > "$PORT/build/moi.layout" || OK=0
    leave moi
    [ "$OK" = 1 ] || {
        cat "$PORT/build/moi.layout" >&2; echo "port.sh: moi's own run of the app failed, after: $*" >&2; exit 1; }
    enter port; AT="$(at port)"
    env ${DATA:+"$DATA=$AT"} ${STORE:+"$STORE=check"} ${STORE:+"CFFIXED_USER_HOME=$AT"} ${STORE:+"XDG_DATA_HOME=$AT/share"} MOI_FILES="$AT" ${SET[@]+"${SET[@]}"} MOI_DUMP=" $*" "$PORT/build/$APP" > "$PORT/build/port.layout" 2>"$PORT/build/port.err" || OK=0
    leave port
    [ "$OK" = 1 ] || {
        cat "$PORT/build/port.err" >&2; echo "port.sh: the port's run failed, after: $*" >&2; exit 1; }
    diff "$PORT/build/moi.layout" "$PORT/build/port.layout" || {
        echo "port.sh: the port's layout (>) is not moi's (<), after: $*" >&2; exit 1; }
    # what the app has had the host's log say, by moi's log-line: his host's
    # own lines end with "heap ready", and each line has the host's stamp before it
    sed -n '/moi: heap ready$/,$p' "$PORT/build/moi.err" | sed -e '1d' -e 's/^.*\] moi: /moi: /' | grep '^moi: ' > "$PORT/build/moi.log" || true
    grep '^moi: ' "$PORT/build/port.err" > "$PORT/build/port.log" || true
    diff "$PORT/build/moi.log" "$PORT/build/port.log" || {
        echo "port.sh: what the port wrote in the log (>) is not what moi wrote (<), after: $*" >&2; exit 1; }
    # what is in an SQLite file, as text: the file itself has SQLite's version in it
    find "$FILES/moi" "$FILES/port" -name '*.db' | while IFS= read -r DB; do
        { sqlite3 "$DB" .dump; echo "-- schema version $(sqlite3 "$DB" 'PRAGMA user_version')"; } > "$DB.dump" 2>&1 || true
    done
    # what the app has written, byte for byte, and that it has written nothing else
    if diff -r -x '*.db' "$FILES/moi" "$FILES/port" > "$PORT/build/files.diff" 2>&1; then
        find "$FILES" -name '*.db.dump' -exec rm -f {} +
    else
        # a file only one side has, one that differs, or a binary one that does,
        # which diff only says; and how long each is, or that it is not there
        cat "$PORT/build/files.diff" >&2
        (cd "$FILES" && find moi port -type f ! -name '*.db' | sed 's/^[a-z]*\///' | sort -u) | while IFS= read -r NAME; do
            cmp -s "$FILES/moi/$NAME" "$FILES/port/$NAME" && continue
            for SIDE in moi port; do
                if [ -f "$FILES/$SIDE/$NAME" ]; then SIZE="$(wc -c < "$FILES/$SIDE/$NAME" | tr -d ' ') bytes"; else SIZE="not there"; fi
                echo "port.sh: $NAME, $SIDE's: $SIZE" >&2
            done
        done
        echo "port.sh: the port's files are not moi's (both are in $FILES), after step $#: $*" >&2; exit 1
    fi
}
# after each step in turn, not only the last: a later one may put back what an
# earlier one changed
COUNT=0
run() {
    check
    SOFAR=""
    for TAP in "$@"; do
        SOFAR="$SOFAR $TAP"
        COUNT=$((COUNT + 1))
        # shellcheck disable=SC2086
        check $SOFAR
    done
    ELEMENTS="$(grep -c -v -E '^((said|paint|rect|label|path|image|shadow|sound|dialog|window|playback|mpv|media-session|http|window-size|camera-open|camera-save|camera-preview|backdrop|backdrop-layer|backdrop-blur|glass-rect|svg|masked-image|fitted-image) |(quit|camera-close)$)' "$PORT/build/moi.layout" || true)"
    # an app that keeps files, started again on the ones it has
    if [ -n "$DATA$STORE" ]; then compare; fi
}
set -f   # a step is no pattern for the shell
# shellcheck disable=SC2086
run $TAPS
SAID="$ELEMENTS elements as moi's, at first and after each of:${TAPS:- no taps}"
MORE="$(sed -n 's/^(from \(.*\))$/\1/p' "$PORT/port.inc" | tr -d '"')"
while IFS= read -r LINE <&3; do
    [ -n "$LINE" ] || continue
    FIXTURES="${LINE%% *}"
    STEPS="${LINE#"$FIXTURES"}"
    [ -d "$PORT/$FIXTURES" ] || { echo "port.sh: no $PORT/$FIXTURES" >&2; exit 1; }
    # shellcheck disable=SC2086
    run $STEPS
    SAID="$SAID; from $FIXTURES:$STEPS"
done 3<<< "$MORE"
echo "port.sh: $APP ok, $COUNT steps, $SAID"
