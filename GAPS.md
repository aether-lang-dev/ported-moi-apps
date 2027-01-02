# What the ports find missing

What Aether, aether-ui and ae3d still have no short way to say, as of the
versions in [`pins`](pins). What has been fixed, and what was decided against,
is in this file's history in git.

## Aether

The session that works on Aether has been told of these.

| Gap | Found by | What the port does |
|---|---|---|
| `std.message` has no second locale to fall back to, and nothing writes a date as a locale has it | `folio` | `packages/moi_i18n` |
| No named settings with defaults, rules and revisions | `sona` | `packages/moi_settings`, on `std.recoverable` |
| Nothing reads a media file's tags, length or cover | `sona` | `packages/moi_metadata`; on Linux not tried |

## aether-ui

The sensors and the camera are proposed in its
`docs/design/titlebar-sensors-media-camera.md`, and not built.

| Gap | Found by | What the port does |
|---|---|---|
| What is drawn on a canvas reaches no screen reader on Windows, iOS or Android | every port | nothing there; on Linux, where it now does, no port has been tried |
| No accelerometer or gyroscope on a phone | `hello` | says there is none |
| Now Playing and the media keys are on macOS only, and the system is not told a speed other than the usual | `sona` | nothing on the other systems; at another speed the system's clock drifts until the next pause or jump |
| No camera | `camera` | says there is none; checked with a stand-in |

## ae3d

None: no port draws in three dimensions.
