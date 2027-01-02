# Sona

A player for the music and video on your own disk: a folder scanned into a library of titles, artists, albums and videos with a search and favourites; a queue that is shuffled, repeated, sorted and kept as M3U playlists; a player with a seek bar, speed, volume, audio and subtitle tracks, subtitles found beside a film or fetched from OpenSubtitles; day and night; a Library panel that slides over the player or is pinned beside it; and a window from 360 points wide to as wide as you like.

Ported to [Aether](https://github.com/aether-lang-dev/aether) from Mohammadreza Hajianpour's [Moi](https://github.com/aether-lang-dev/ported-moi-apps/tree/upstream), where it is [`examples/sona/main.moi`](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/sona/main.moi) and the 22 files of [`examples/sona/sona/`](https://github.com/aether-lang-dev/ported-moi-apps/tree/upstream/examples/sona/sona) in Chez Scheme, the largest of his apps.

![Sona, the Aether port](screenshot.png)

The port playing one of Moi's own test films, to no speaker, with the Library pinned beside it.

| | |
|---|---|
| Moi's source | [`examples/sona/main.moi`](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/sona/main.moi), with [`sona/app.moi`](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/sona/sona/app.moi), [`model`](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/sona/sona/model.moi), [`view`](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/sona/sona/view.moi), [`transport`](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/sona/sona/transport.moi), [`collection`](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/sona/sona/collection.moi), [`catalog`](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/sona/sona/catalog.moi), [`menu`](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/sona/sona/menu.moi), [`tracks`](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/sona/sona/tracks.moi), [`header`](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/sona/sona/header.moi), [`welcome`](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/sona/sona/welcome.moi), [`art`](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/sona/sona/art.moi), [`icons`](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/sona/sona/icons.moi), [`sheet`](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/sona/sona/sheet.moi), [`frame`](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/sona/sona/frame.moi), [`playlist`](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/sona/sona/playlist.moi), [`waveforms`](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/sona/sona/waveforms.moi), and those written by hand, below |
| Moi's own notes | [`examples/sona/README.md`](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/sona/README.md) |
| The port | [`sona.ae`](sona.ae), of which some 4,300 lines are written by [the translator](../tools/aether.ss), and [`hand.ae`](hand.ae), 1,300 lines written by hand, which the translator puts in before `main` |
| What the translator is told | [`port.inc`](port.inc): the source, the window's title and size, the name its store is kept by in the check, and the steps. [`hand.inc`](hand.inc): which of Sona's functions are written by hand and what each takes and gives; what the fields of its three records hold where its Scheme starts them as `#f` or `'()`; that a row of the library is a track or a group; what the host's own messages and a few of the app's carry; and what three functions take, where their calls do not say |
| Packages | Moi's `moi-settings`, `moi-metadata`, `moi-icons` and `moi-playback`, ported to Aether in [`moi_settings/`](moi_settings/), [`moi_metadata/`](moi_metadata/), [`moi_icons/`](moi_icons/) and [`moi_playback/`](moi_playback/). `moi-mpv` is "All rights reserved" and was not read: [`moi_mpv/`](moi_mpv/) is written afresh on libmpv's public headers. What Sona uses of Moi's own `moi/database` is in [`moi_database/`](moi_database/); its `moi/files`, `moi/window`, `moi/media-session`, `moi/http` and the rest of `moi/canvas` are in [the runtime](../moi_ui.ae) |
| Checked | 461 steps in nine runs, the same from both: see below |

## Running it

From the root of this repository:

```sh
./port.sh sona
```

```sh
sona/build/sona
sona/build/sona ~/Music/some-song.m4a
```

The first translates Moi's source, builds it and checks it; the second opens the window, and the third opens it on a file. To build it without the check, which is the slow part, `./port.sh --skipTests sona`: the port is then built and not held to Moi's. What `port.sh` needs is in [the ports' README](../README.md#running-it), and the `sqlite3` command besides; Moi's `./moi deps` fetches the five packages Sona pins, for Moi's side of the check. To play anything the port needs libmpv where the program runs (`brew install mpv`, or `MOI_MPV_LIB` naming the library): without it Sona opens, lists and searches, and says it can not play a file.

**Choose folder** scans a folder and those in it; **Open files** plays one. A row plays its track, **+** puts it in the queue, the dots after it are its menu. The sun is day and night, the pin keeps the Library beside the player.

It runs from where it was built: the port reads Sona's pictures, fonts and its two icons from `examples/sona/assets` of Moi's checkout (`upstream/` at the root of this repository), and Moi's 32 icons from `packages/moi_icons/icons`.

## Where it keeps what

Where Moi's does, in `data` of the user's own preferences directory, `~/Library/Application Support/moi/Sona/` on macOS, or of the directory of another name if `SONA_STORE` gives one: `settings.scm` (what is liked, how loud, day or night, the panel pinned, the library's folder) with the file before it as `settings.scm.prev`; `library.db`, an SQLite file of the folder's tracks; the OpenSubtitles key and language; the subtitles it has fetched; and where a film was left.

## The view, as blocks

Sona's screens are written in the builder style aether-ui calls a
[DSL with Scope](https://github.com/aether-lang-dev/aether-ui/blob/main/docs/guide/dsl-with-scope.md): nested blocks that read as a description of the
screen and are code that runs ([more in the ports' README](../README.md#views-as-blocks)).
The translator makes them from Moi's nested forms. This is the end of the
welcome screen, in [Moi](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/sona/sona/welcome.moi) and in
[`sona.ae`](sona.ae), the painter's body left out of both:

```scheme
(view/stack 'welcome 'start 'start
  (layer 'identity (fn [t n w h] ...))
  (at x (+ y 76) width 52
    (if (or d.folder d.scanning)
      (welcome-action d 'browse "Browse library" '(library) #t)
      (welcome-action d 'scan "Choose folder" '(scan) #t)))
  (at x (+ y 138) width 49 (welcome-action d 'open "Open files" '(open) #f)))
```

```aether
stack("welcome", "start", "start") {
    painted() callback |node: int| { ... }
    spacer("identity")
    at(x, y + 76.0, fixed(width), fixed(52.0)) {
        if d.folder != none || d.scanning {
            welcome_action(d, "browse", "Browse library", msg("library"), true)
        } else {
            welcome_action(d, "scan", "Choose folder", msg("scan"), true)
        }
    }
    at(x, y + 138.0, fixed(width), fixed(49.0)) {
        welcome_action(d, "open", "Open files", msg("open"), false)
    }
}
```

`stack` makes an element and runs its block inside it; each `at` places what
its own block makes; the `if` is an ordinary `if`, choosing which button is
built; `welcome_action` is an ordinary function that adds a button to
whichever block calls it. `painted()` hands the next element a closure that
draws it with AeVG, which is how Sona paints its own buttons, sliders, covers
and backgrounds: `sona.ae` has 44 of them.

## What is written by hand

`tools/aether.ss` writes Sona's records, its model, its whole `update`, its views and every painter. Of its 3,300 lines some 500 are not translated but written again in Aether, in [`hand.ae`](hand.ae), each to do what his does, and held to it by the same check:

- [`sona/index.moi`](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/sona/sona/index.moi) and `scan` of [`sona/catalog.moi`](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/sona/sona/catalog.moi): the folder walked and the index kept in SQLite. `scan` is functions inside a function that call one another and change what is around them, over hashtables; the translator has no way to say that yet.
- [`sona/settings.moi`](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/sona/sona/settings.moi), and `restore` and `selection` of `app.moi`: `prefs/defsettings` is moi-settings' macro, whose rules are functions of Scheme's data.
- [`sona/subtitles.moi`](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/sona/sona/subtitles.moi) and [`sona/matches.moi`](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/sona/sona/matches.moi): OpenSubtitles, which is JSON, ports of text and a sort.
- [`sona/documents.moi`](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/sona/sona/documents.moi) with `read-m3u` and `write-m3u` of `playlist.moi`: a playlist read a line at a time.
- [`sona/background.moi`](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/sona/sona/background.moi): a cover blurred a byte at a time; `decode` of `model.moi`; and `title-parts` and `paint-title` of `transport.moi`, a title cut into pieces by a loop that is not a tail call.
- What joins the app to the player: the picture's size, the frame drawn, the tracks as the app has them, the stand-ins' notes.

Not written at all, because nothing reaches them on a desktop: `prepare-shelf` and `panel-painters`, which warm Android's painters, and `apply-names`. `playback/document-provider?` is Android's, and is taken to be false where the translator meets it, so what hangs on it is left out.

## Playback

[`moi_playback`](moi_playback/) is moi-playback's words over [`moi_mpv`](moi_mpv/), our own binding to libmpv, found when the program runs. In a window Sona really plays: a file is loaded, played, paused, sought, sped up and made louder by mpv, its length and place are mpv's, its audio and subtitle tracks are listed and chosen, a subtitle file is added, and a film's frames are taken from mpv's software renderer as pixels in memory and drawn in the canvas by AeVG, thirty times a second while it plays. It was run so, with no window and to no speaker (`AETHER_UI_HEADLESS=1`, `MOI_MPV_QUIET=1`, which is mpv's `ao=null`), on Moi's own test media: `0.m4a`, opened by its dialog, showed 0:05 of 1:11 some six seconds later, and `4.mp4` its picture at 0:04 of 0:20. The screenshot above is made the same way.

In a window the full screen button gives the window the whole screen as well as turning the layout, and the picture has its rounded corners. Not there in a window: mpv's own keys (`player-keys!`); brightness; and the network, so OpenSubtitles can not be reached (`std.http.client` has what it would take, and it has not been tried). On macOS a song is in Control Centre's Now Playing, with its cover, and the media keys work it; his `moi/media-session` has that on Android only. It was tried through aether-ui's driver, which presses each key and says what the app told of itself, and not with a real key, and the system was not looked at. Played at another speed, Control Centre's clock drifts until the next pause or jump, since aether-ui has no word for a speed. A film is not shown there, as in his.

Nothing was heard, so that the sound is right is taken on mpv's word.

In the check nothing is played. Both sides are given the same stand-in player ([`tools/aether/player.sls`](../tools/aether/player.sls) for his, `stand_in` of `moi_mpv` for the port): a file that is there loads, is as long as its name says (60 seconds and 15 a character), is a film if its name ends as one does, fails if it has no bytes, and moves only by the seconds the steps let go by. So the app's whole answer to a player is driven: loading, ready, playing, a place sought, the end of a track, a failure. In the same way tags are stood in for (three of Moi's files have a title, an artist and an album, the rest none; no file has a cover), the system's media session (there, and noted), the network (`http/` here is what OpenSubtitles answers, and nothing is sent), the window's title bar and buttons, the clock and `random`.

## How it is checked

`port.sh` runs Moi's own app, with no window, and the port through the same 461 steps, and compares what each has on screen after every one: each element's place, size, state and name; what every painter paints, box by box, gradient by gradient and label by label; and what each asked of the player, the window, the media session and the network, line for line. They must be the same to the letter. So must the files each has written: `settings.scm` and the one before it byte for byte, the playlists, the subtitles fetched, the key, and `library.db` as `sqlite3`'s `.dump` says it. After the last step of each run the app is started once more on what the run left.

The steps are the `taps` of [`port.inc`](port.inc), 377 of them in a window of 1,040 by 762, and eight runs more:

- the welcome page, its menus closed by their button, by Escape and by a tap outside; the Library and the Queue empty; dialogs cancelled; Moi's test media scanned as the library, with what the scan says on its way; titles, artists, albums and videos, a group opened and queued, a search, nothing found, the liked;
- a track played, paused, sought, the next and the one before; shuffle, by the check's numbers; repeat all, one and off as a track ends; liked and not; the queue reordered, sorted three ways, emptied to one; playlists saved, refused, opened;
- a file of no bytes, which fails; a film with subtitles beside it, its audio and subtitle tracks, a subtitle file chosen; OpenSubtitles with no key, a key pasted, a search, a download, the language turned, the key forgotten;
- speeds, mute, the volume and the 400 ms it waits before it is kept; day; the panel pinned and let go; full screen, taps on each side and in the middle twice, the wheel, drags, the controls hidden; the player's own keys; the place a film was left at, kept and gone back to;
- files dropped on the window, a file the system opens, the system's media controls, the app put aside, taken up and ended; the library scanned again, a scan stopped, a folder forgotten;
- [`fixtures-linux/`](fixtures-linux/): Linux, where Sona draws the window's own buttons; [`fixtures-compact/`](fixtures-compact/), 420 by 700, where the Library is a sheet from below; [`fixtures-small/`](fixtures-small/), 360 by 300, where the player is a strip; [`fixtures-tiny/`](fixtures-tiny/), too small for anything;
- [`fixtures-damaged/`](fixtures-damaged/), a `settings.scm` cut short with a good one before it; [`fixtures-lost/`](fixtures-lost/), both damaged; [`fixtures-kept/`](fixtures-kept/), settings of a folder that is gone; [`fixtures-legacy/`](fixtures-legacy/), settings as Sona's first versions wrote them.

[`documents/`](documents/) is the check's own: songs that are no songs, a clip with subtitles beside it, playlists, a folder of folders. Moi's test media are read where they are, in his checkout, and are not copied here. Since Sona keeps a file's path, in an element's key and in its settings, both sides are run in one place, turn about.

`(settled)` in `port.inc` has the work a step sets going finish before the next step, on both sides. Sona saves its settings one save at a time, and a save asked for again before it began is never done; which one that is was a matter of how fast Moi's workers were, and the file before the last showed it.

Nothing of the user's is touched: each side is given a home of its own for the run and the name `check` to keep its store by.

Not covered here, beside what is in [the ports' README](../CHECK.md):

- Covers: none of the stand-in's files has one, so a cover's picture, the sleeve, the blurred picture behind the player, `masked-image`, `fitted-image` and the media session's artwork are never on show in the check. They are written, and in a window a file's cover is read by Moi's own native code.
- Covers are not kept in `library.db`: `moi_database` has no blobs, so the column is always empty and a library opened again has none until it is scanned.
- A file that can not be loaded at all, a save of the settings that fails, a work that runs out of time: no step can make them.
- The Library sheet dragged: his has no handler for it, so there is nothing to drag.
- Bundled tracks, which Sona no longer has, and Android: a document provider, `content://` addresses, folder grants.
- What a package paints itself: Moi's icons draw by his canvas, not the check's, so of an icon the check sees that it is painted and not how.
- In a window the title bar is Sona's own, and the window is dragged by it: with the system's buttons in it on macOS, and with Sona's own on Linux and Windows. Where a press in the bar goes was asked of aether-ui's test driver with no window on screen. What Linux and Windows show was seen on macOS, told it was Linux (`MOI_PLATFORM=linux`), where Sona's minimise button minimised the window; on those systems themselves it was not run. Dragging a real window, and full screen, were not tried. OpenSubtitles is not reached, since the port has no network yet, and says so as an address that can not be reached does.
- Seen in a window with nobody at it, through aether-ui's driver, and in pictures of it: the panels' glass with what is behind them blurred (AeVG's `backdrop_blur`), a cover and a film with round corners (`image_mask`), the icons (`vg.icon`), files dropped on the window, and **Add files** asking for his types and taking two files. The system's own dialog was not put up, nothing was dragged by hand, and the window was not seen on a screen at its full size.
- A library of many thousands of tracks is merged by going through lists, where his has hashtables.

## The picture

```sh
MOI_MPV_QUIET=1 CFFIXED_USER_HOME=$(mktemp -d) ./shot.sh sona \
    folder=$PWD/upstream/examples/sona/tests/media 520,499 wait wait 942,52 wait 760,533 wait wait wait wait wait
```

[`shot.sh`](../shot.sh) runs the port with no window and asks aether-ui's test driver for a screenshot. The steps choose Moi's test media as the library, pin the panel and play a film; the home is one made for the picture, and nothing is heard.
