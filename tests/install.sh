#!/bin/sh
# Exercise the exact piped installer against an unpublished source archive.
set -eu
: "${MOI_SDK:?Set MOI_SDK to an isolated SDK root}"
export HOME="$MOI_SDK/installer home"
export XDG_CONFIG_HOME="$HOME/.config" ZDOTDIR="$HOME"
mkdir -p "$HOME"
export FIXTURE
FIXTURE=$(mktemp -d "$HOME/fixture.XXXXXXXX")
trap 'rm -rf -- "$FIXTURE"' EXIT
export REAL_CURL
REAL_CURL=$(command -v curl)
export MOI_TEST_RELEASE
MOI_TEST_RELEASE=$(tr -d '\r\n' < VERSION)
git archive --prefix="moi-$MOI_TEST_RELEASE/" --format=zip --output="$FIXTURE/moi-source.zip" HEAD
cat > "$FIXTURE/curl" <<'STUB'
#!/bin/sh
case "$*" in
    *moi-meta/moi/releases/latest) echo "https://github.com/moi-meta/moi/releases/tag/v$MOI_TEST_RELEASE" ;;
    *moi-meta/moi/releases/download/v"$MOI_TEST_RELEASE"/*)
        while [ "$1" != -o ]; do url=$1; shift; done
        cp "$FIXTURE/${url##*/}" "$2" ;;
    *) exec "$REAL_CURL" "$@" ;;
esac
STUB
chmod +x "$FIXTURE/curl"
export PATH="$FIXTURE:$PATH"
printf '%064d  moi-source.zip\n' 0 > "$FIXTURE/SHA256SUMS.txt"
unset MOI_VERSION
case ${MOI_TEST_RELEASE%%+*} in
    *-*) if sh install.sh >"$FIXTURE/default" 2>&1; then exit 1; fi
         grep -q 'Expected a stable moi release' "$FIXTURE/default"
         export MOI_VERSION="$MOI_TEST_RELEASE" ;;
esac
if sh install.sh; then echo 'Accepted an invalid checksum' >&2; exit 1; fi
test ! -e "$HOME/.moi/bin/moi"
(cd "$FIXTURE"; if command -v sha256sum >/dev/null; then sha256sum moi-source.zip; else shasum -a 256 moi-source.zip; fi) > "$FIXTURE/SHA256SUMS.txt"
cat install.sh | sh
case ${MOI_TEST_RELEASE%%+*} in
    *-*) echo '# preserved launcher' >> "$HOME/.moi/bin/moi"
         cp "$HOME/.moi/bin/moi" "$FIXTURE/launcher" ;;
esac
MOI_VERSION="$MOI_TEST_RELEASE" sh install.sh
if [ -f "$FIXTURE/launcher" ]; then cmp "$FIXTURE/launcher" "$HOME/.moi/bin/moi"; fi
. "$HOME/.moi/env"
test "$(command -v moi)" = "$HOME/.moi/bin/moi"
moi new "$FIXTURE/Test & spaces" --pin
test "$(cat "$FIXTURE/Test & spaces/.moi-version")" = "$MOI_TEST_RELEASE"
moi test "$FIXTURE/Test & spaces"
echo 'PASS source verification, repeated install, activation and generated project'
