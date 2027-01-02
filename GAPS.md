# What the ports find missing

What Aether, aether-ui and ae3d still have no short way to say, as of the
versions in [`pins`](pins). What has been fixed, and what was decided against,
is in this file's history in git.

## Aether

None of these has been sent upstream, but for the pull request named.

| Gap | Found by | What the port does |
|---|---|---|
| A function named `daylight` or `timezone` does not compile in C: `<time.h>` has variables of those names, and the compiler's list of names to keep clear of has not | `sona` | the translator writes `daylight_` |
| No upper case beyond A to Z: `std.unicode` has `lower` and `casefold`, and no `upper` | `folio` | `to_upper`, which is enough for its three folders |
| `std.message` has no second locale to fall back to, and nothing writes a date as a locale has it | `folio` | `packages/moi_i18n`; it also needs [aether-lang-dev/aether#4334](https://github.com/aether-lang-dev/aether/pull/4334), not in a release yet |
| `contrib.sqlite` has no words for a busy timeout, a transaction or a savepoint | `folio` | SQL through `exec`, in `packages/moi_database` |
| No named settings with defaults, rules and revisions | `sona` | `packages/moi_settings`, on `std.recoverable` |
| Nothing plays a file of music or video | `sona` | `packages/moi_mpv`, on libmpv, and `packages/moi_playback` |
| Nothing reads a media file's tags, length or cover | `sona` | `packages/moi_metadata`; on Linux not tried |
| Nothing writes a PDF | `tally` | `packages/moi_pdf`: one table in one font |

## aether-ui

The last three are proposed in its `docs/design/titlebar-sensors-media-camera.md`, and not built.

| Gap | Found by | What the port does |
|---|---|---|
| What is drawn on a canvas reaches a screen reader on macOS only | every port | nothing on the other systems |
| Shapes held by `vg.kept` are not made again, and are still drawn one by one in each frame | `daybreak`, whose sky then takes some 50 million instructions a frame | its sky moves only with `MOI_MOTION=1` |
| No accelerometer or gyroscope on a phone | `hello` | says there is none |
| No media keys or Now Playing | `sona` | not there |
| No camera | `camera` | says there is none; checked with a stand-in |

## ae3d

None: no port draws in three dimensions.
