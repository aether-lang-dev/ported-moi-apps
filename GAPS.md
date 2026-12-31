# What the port finds missing

Translating moi's apps finds what Aether, its standard library, aether-ui
(AeVG with it) and ae3d have no short way to say. This lists only what is
open as of Aether 0.1053.0 and aether-ui `56928c93`: each gap with the app
that found it, what the port does instead, and where it stands. What was
found and has since been fixed, and what turned out to be no gap, is in this
file's history in git.

## Aether, the language and compiler

| Gap | Found by | What the port did | Status |
|---|---|---|---|
| A module's imports are looked for beside it, in aether-ui's `lib` and `src`, where the compile ran and among the installed packages, but not beside the program that imports it: `packages/moi_swatches/module.ae`, imported by `palette.ae`, could not `import moi_ui`, which is beside `palette.ae` (E: "unresolved import 'moi_ui': no module of that name was found in .../moi_swatches (beside this module), ..."). So a package of a program can not use another module of that program | `palette`, whose swatch is an element made by a package, on 0.1020.0 | `moi_ui.ae` and `moi_theme.ae` are linked into the package's directory, by `port.sh`; the module is still one, and its state shared, as the check shows | Open: found by the error, not asked upstream |
| A program's function named as one of C's own, `daylight` of `<time.h>`, compiles in Aether and not in C | `sona`, whose `daylight?` is one, on 0.1020.0 | the translator writes `daylight_`, as it does for Aether's own words | Open: still so on 0.1053.0 |

## Aether, the standard library and contrib

| Gap | Found by | What the port did | Status |
|---|---|---|---|
| Nothing writes a PDF | `tally`, on 0.1010.0 | `packages/moi_pdf`, translated from moi-pdf (MIT, its font OFL): one table in one font | Open: a candidate for `contrib`, not sent upstream |
| No upper case but of A to Z: `std.string`'s `to_upper` knows those, and `std.unicode` has `lower` and `casefold` and no `upper`. Scheme's `string-upcase` is all of Unicode's | `folio`, which writes a note's folder in capitals on its card, on 0.1020.0 | `to_upper` as it is: Folio's three folders are plain letters | Open: still so on 0.1053.0, not sent upstream |
| Nothing for an app's messages in more than one language: no catalog, no word for which way a language is written, none for the form a count takes or for a number in a language's own digits | `folio`, on 0.1020.0 | `packages/moi_i18n`, translated from moi-i18n (MIT) | Open: a candidate for `contrib`, not sent upstream |
| `contrib.sqlite` has no word for how long a busy file is waited for (`sqlite3_busy_timeout`), which moi's host sets to a quarter of a second, and none for a transaction or a savepoint | `folio`, on 0.1020.0 | `PRAGMA busy_timeout = 250` through `exec`; `BEGIN IMMEDIATE`, `COMMIT`, `SAVEPOINT` and the rest written out in `packages/moi_database` | Open: its README says a transaction is `exec`; not asked upstream |
| Nothing keeps a program's settings as named values: a schema with defaults and rules, and a version that is brought up to date. `std.recoverable` keeps a file and the one before it to go back to, and no more | `sona`, by way of moi-settings, on 0.1020.0 | `packages/moi_settings`, translated from moi-settings (MIT), on `std.recoverable` for the file, with a reader and writer of Scheme's text of its own | Partly done: `std.recoverable` (0.1022.0, mended in 0.1024.0) keeps the file and the one before it; named values with defaults, rules and revisions are still the package's |
| Nothing plays a file of music or video. `std.audio` mixes sounds it is given whole; `contrib.avcodec` decodes | `sona`, on 0.1020.0 | `packages/moi_mpv`, written afresh on libmpv's public C API, found when the program runs and not linked; `packages/moi_playback` over it | Open: a candidate for `contrib`, not sent upstream |
| Nothing reads a media file's tags, length or cover | `sona`, by way of moi-metadata, on 0.1020.0 | `packages/moi_metadata`: moi-metadata's own native code (MIT), AVFoundation on macOS and MediaInfo on Linux, behind an Aether module | Open: not sent upstream; Linux not tried |
| No client for one HTTPS request was tried: `std.http` has `get` and `post`, and `sona` asks OpenSubtitles with headers of its own and a limit on what comes back | `sona`, on 0.1020.0 | in a window `http_fetch` fails as an address that can not be reached does, and the app says so; in the check both sides answer from files | Open: not tried, the network was not to be used |

## aether-ui, and AeVG

| Gap | Found by | What the port did | Status |
|---|---|---|---|
| Nothing is kept from one frame to the next: a view is painted by `vg.scene_clear` and every shape sent again, each path as text and each run of glyphs by `text_path_in`, all of it parsed again. moi's host keeps its scene | `daybreak`, whose moving sky takes nearly all of a processor, on aether-ui `59611574` | painted again only when something looks other than it did | Open: asked of the aether-ui session on 2026-12-23; `e72effa2` keeps the points of a path drawn again unchanged, which halved it |
| Two weights of a font where moi's themes have four: a face is opened by `vg.font_open`, and nothing chooses a weight of it | every port, on aether-ui `59611574` | a file for each weight, where `fonts/` has it; medium is regular and semibold bold where it has not | Open: by design, the aether-ui session says, `font_open` reading one face of a file, so a weight is a file |
| No accelerometer or gyroscope, though aether-ui has iOS and Android backends. moi has `(moi/accelerometer)`, `(moi/gyroscope)` and `(moi/close-sensor)` | `hello`, whose Motion tab shows three axes, on aether-ui `1f0b9706` | `accelerometer` gives nothing, as moi's does on a desktop: the tab says No accelerometer, and the code that draws the readings is translated and never run | Open: found by reading the source, not sent upstream |
| Text drawn as a font's paths has only the letters that font has, each where the one before it ends: a script the font lacks is boxes, and Arabic letters would not be joined or run right to left | `folio`, whose interface is in Persian too, on aether-ui `74f300a0` | a run of such a script is drawn by the system's own text (`vg.text_sized`), as emoji are, in the colour it is given; a line of two scripts is not reordered | Open: seen in a picture of the port, not sent upstream |
| No word for a title bar the app draws and the window is dragged by, with room left for the system's buttons (moi's `window/titlebar!`) | `sona`, on aether-ui `a19be76f` | `titlebar!` says no in a window, and Sona draws its heading under the system's title bar, as it does where moi's host gives it none; so its own buttons for the window, which it draws only in its own title bar, are not on show. In the check both sides are stood in for and noted | Partly done: the least size, the window made small, large, as it was or the whole screen, and kept on top came in `6db3d4aa` and the runtime uses them; a title bar of the app's own remains |
| The system's media keys and Now Playing (moi's `moi/media-session`, which moi has on Android only) | `sona` | not there in a window; in the check stood in for and noted on both sides | Open: not looked for in aether-ui |
| No camera: nothing lists the cameras there are, asks the system whether one may be used, opens one, says what has become of it, gives its frames, draws the latest in a box, or gives it as a PNG. moi has `moi/camera`: `devices`, `open!`, `status` (pending, ready, denied, disconnected, unavailable, busy), `update!`, `width`, `height`, `preview` and `png`, on SDL's cameras and Android's Camera2. aether-ui has iOS, Android and desktop backends | `camera`, which is nothing else, on aether-ui `dc7ca50b` | there is no camera: `camera_devices` gives none, as moi's does on a host without one, so the app says Camera unavailable. The app is translated whole, and checked with a stand-in on both sides that opens nothing. A real one would need those eight words, with the permission asked only on `open`, a frame as RGBA the canvas can draw, and a way to save one | Open: found by reading the source, not sent upstream; nothing was tried against a real camera, on purpose |

## ae3d

| Gap | Found by | What the port did | Status |
|---|---|---|---|
