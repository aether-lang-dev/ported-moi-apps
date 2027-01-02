# The packages

Moi's packages that the apps use, in Aether. The ports are in
[the ports' README](../CHECK.md).

Tally counts and exports with three of moi's packages, and Daybreak asks
what is typed in it to keep the rules of a fourth. Their code is MIT, each
with his notice, which is here beside what is translated from it. They
are modules of their own, which know nothing of `moi_ui.ae`, and could go
into Aether's library or anybody's program. `port.sh` links into a port those
it imports. Palette's two are another matter, not MIT and not translated:
the sixth module here is written afresh for it, and does know `moi_ui.ae`.
Folio translates with a seventh of his, `moi-i18n`, MIT as the first four
are. The eighth module is no package of his but moi's own library for
SQLite, of which it has what Folio uses; it knows `moi_ui.ae` too, a row
being a `Part`.

| Module | From | What it is | Not in it |
|---|---|---|---|
| `packages/moi_csv` | `moi-csv` 0.4.0 | now Aether's `std.csv`, which was made from this, under moi-csv's names: records read strictly from UTF-8, quotes and all, each error with its record and field, limits, a stop asked for; records written plainly, or safely for a spreadsheet | reading from a port a piece at a time: it takes all the bytes |
| `packages/moi_datetime` | `moi-datetime` 0.4.0 | Gregorian and Jalali dates from an instant and from each other, in English and Persian, numbers or the month's name. The Gregorian calendar is `std.time.calendar`'s and the Jalali `std.time.jalali`'s, which Aether made from this | time zones and their table, times of day, adding days and months, the instant of a date |
| `packages/moi_pdf` | `moi-pdf` 0.4.0 | all of it: a table as an A4 PDF, its font embedded, Persian shaped and laid right to left | nothing; the row that starts a page is an empty one, not the symbol `page-break` |
| `packages/moi_forms` | `moi-forms` 0.6.0 | all of it: rules for what is typed in a form, the first of a field's that objects, and what is wrong field by field | nothing; a rule is a value that `check` asks, not a function, and two fields of one key are not refused |
| `packages/moi_sound` | written afresh, for what Daybreak uses of `moi-sound` 0.4.0 | a sound loaded, played at a volume, over itself if it is asked for again, and let go of, on `std.audio` | pitch, pan, looping, fades, groups, and stopping one: `std.audio` has them |
| `packages/moi_swatches` | written afresh, for what Palette uses of `moi-swatches` 7.0.0 and `moi-spectrum` 5.0.0, which are not MIT: see below | five shades of a hue, a colour as `#RRGGBB`, and a button that is a swatch of one | all else of theirs, which was not looked at |
| `packages/moi_i18n` | `moi-i18n` 0.6.0 | a message in the reader's language or the nearest that has it, a list turned to suit the way a language is written, and dates in its digits and order | the form a count takes and numbers, which are Aether's `std.plural` and `std.number`; which way a language is written is asked of `std.language` |
| `packages/moi_database` | moi's own `moi/database` and `moi/private/sqlite`, in part, on Aether's `contrib.sqlite` | a file opened and brought up to date by the migrations it has not had, statements with values bound to them, rows as vectors, and a transaction, one inside another a savepoint | blobs, `define-entity` and what is made of it, `last-insert-id`, and his refusal of a linked path |

Sona's five each have a `check.sh` of their own beside the port's check,
which plays nothing: three of them have a stand-in for it (`stand_in`), as
`moi_sound` has `silent`, and their own checks play moi's test media to no
speaker.

| Module | From | What it is | Not in it |
|---|---|---|---|
| `packages/moi_settings` | `moi-settings` 0.4.0 | a schema of fields with defaults and rules, a revision and a migration; the text of some settings; a file saved with the one before it kept as `.prev`, and restored from either. The file keeping is `std.recoverable`'s. Written by his Scheme and by this, 48 files are the same byte for byte | `open`, `get`, `set!` and `snapshot`, and the save done off the thread; numbers Scheme reads and Sona does not write (`1/2`, `#x1F`, more than 64 bits). |
| `packages/moi_metadata` | `moi-metadata` 0.5.0 | a folder's entries, with a version of each; a file's title, artist, album and length; its cover as pixels. His native code for macOS and Linux, unchanged, behind an Aether module | Windows and Android; a bitmap of the cover, which is the runtime's to make. Linux is not tried |
| `packages/moi_icons` | `moi-icons` 0.5.0 | his 32 icons, where each is, and each drawn about a point in a colour, by the runtime's `canvas_svg` | nothing |
| `packages/moi_playback` | `moi-playback` 0.6.0 | a file loaded, played, paused, sought and closed, how far and how long, volume, speed, the picture's size, over `moi_mpv` | the pickers, which are `moi/documents`'; `video!` and `fullscreen!`, which are a window's; Android's documents |
| `packages/moi_mpv` | written afresh on libmpv, for what Sona uses of `moi-mpv` 6.0.0, which is not MIT: see below | one mpv player: load, play, pause, seek, the end of a file, volume, mute, speed, tags, audio and subtitle tracks, keys for mpv's own bindings, the video as RGBA frames in memory, and OpenSubtitles' hash of a file | `rounded-video!`, `player-action` and the rest of what is a window's or a document provider's; all else of theirs, which was not looked at |

`moi-mpv` is "All rights reserved". Its source was not opened, read, copied
or translated: of the package only its README and the names in its
`moi-editor.json` were looked at. `packages/moi_mpv` is written from
libmpv's own public headers, `mpv/client.h` and `mpv/render.h` of mpv 0.42.0.
The binding is MIT; libmpv is not. mpv is under the GPL, version 2 or later,
as it is usually built, Homebrew's among them, and under the LGPL 2.1 or later
built with `-Dgpl=false`; the FFmpeg it is built on has terms of its own. None
of that is in this tree, and whoever gives an app out together with libmpv has
those licences to meet.
Because libmpv is usually GPL, Aether will have no `contrib` module for it: the
binding stays here.
libmpv is not linked: the module's C finds it when the program runs, and
where there is none says what to install. Its `check.sh`, and
`moi_playback`'s, play moi's test media to no speaker (`ao=null`) and no
window.

`moi-swatches` and `moi-spectrum` are "All rights reserved". Their source
was not read, copied or translated; moi's own tools fetch and load them, to
run his Palette for the check and to tell the translator which of the app's
words are theirs. `packages/moi_swatches` was written from what his Palette
shows when it runs: each button's size, name and state in the check, the five
colours of each of the 24 hues the app steps through, and a picture of its
first frame for how a swatch is drawn. The colours are the textbook's HSV to
RGB, with a saturation and a value for each shade that were fitted to those
120 colours and give every one of them. Unlike the others this module imports
`moi_ui.ae`, because it makes an element; Aether looks for a module's imports
beside it, so `port.sh` links `moi_ui.ae` and `moi_theme.ae` there.

Aether's library has `std.csv`, `std.time.jalali` and `std.recoverable`
now, the first two made from these packages, and `moi_csv`, `moi_datetime`
and `moi_settings` sit on them. It has nothing for a PDF or for
a form. For languages it has `std.language`,
`std.plural`, `std.number` and `std.message`, and `moi_i18n` has what they
have not: see [GAPS.md](../GAPS.md).

Daybreak's own files are not copied. Its landscape, balloon and icons were
drawn for it, and its sound is what `tests/tone.ss` of moi-sound writes, byte
for byte, all of it MIT; its fonts, Outfit and DM Serif Display, are under the SIL Open
Font License, whose text is beside them in `examples/daybreak/assets/fonts`.
The port reads them from there.

`packages/moi_pdf/vazirmatn.ttf` is Vazirmatn Regular 33.003, unmodified, and
`metrics.bin` the table moi-pdf makes from it, both copied from the package.
They are under the SIL Open Font License 1.1, Copyright 2015 The Vazirmatn
Project Authors; the whole of it is in `packages/moi_pdf/LICENSE`, which must
go wherever they do. A PDF made with the font is not under it.

An error these raise in his is a panic here, whose reason `moi_csv.error_of`
takes apart, so that his `(guard ...)` is a `try` and `catch`.

The generated file's header says where it is from: moi's commit, and for
each of the app's files the last of his commits to change it.

## Not ported from

`moi-mpv`, `moi-spectrum` and `moi-swatches` are "all rights reserved", not
MIT: nothing is copied or translated from them. Palette, which uses the last
two, is ported all the same, its own code being MIT: what it uses of them is
written afresh in `packages/moi_swatches`, from what the running app shows
and not from their source (The packages, above). `moi-mpv` was not read:
`packages/moi_mpv` is our own binding to libmpv, from libmpv's public
headers, and Sona is ported on it. `moi-tapsell` wraps a
proprietary SDK. See [GAPS.md](../GAPS.md) for what the ports find missing in
Aether, aether-ui and ae3d.
