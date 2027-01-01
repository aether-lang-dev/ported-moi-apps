# Folio

A notebook that needs no network: notes in three folders, a search of their titles and what is in them, an editor with a sheet to move a note and a dialog before a change is thrown away, an interface in English or Persian that turns round with its language, a page for each visit with a way back, and an SQLite file the notes and the place the reader was at are kept in.

Ported to [Aether](https://github.com/aether-lang-dev/aether) from Mohammadreza Hajianpour's [Moi](https://github.com/aether-lang-dev/ported-moi-apps/tree/upstream), where it is [`examples/folio/main.moi`](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/folio/main.moi) in Chez Scheme.

![Folio, the Aether port](screenshot.png)

The port, as it opens on a notebook it has just made.

| | |
|---|---|
| Moi's source | [`examples/folio/main.moi`](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/folio/main.moi), with [`folio/model.moi`](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/folio/folio/model.moi), [`folio/view.moi`](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/folio/folio/view.moi) and [`folio/messages.moi`](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/folio/folio/messages.moi) |
| Moi's own notes | [`examples/folio/README.md`](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/folio/README.md) |
| The port | [`folio.ae`](folio.ae), written by [the translator](../tools/aether.ss) and not by hand |
| What the translator is told | [`port.inc`](port.inc): the source, the window's title, what four of the app's words give (a note is a vector of four, and its Scheme does not say of what), the name its notebook is kept by in the check, and the steps of the check |
| Packages | Moi's `moi-i18n`, ported to Aether in [`moi_i18n/`](../packages/moi_i18n/). What Folio uses of Moi's own `moi/database` is in [`moi_database/`](../packages/moi_database/), on Aether's `contrib.sqlite`; its `moi/navigation` is in [the runtime](../moi_ui.ae). |
| Checked | 190 steps, the same from both: see below |

## The view, as blocks

A view here is nested blocks that read as a description of the screen and are code that runs: the style aether-ui calls a [DSL with Scope](https://github.com/aether-lang-dev/aether-ui/blob/main/docs/guide/dsl-with-scope.md) ([more in the ports' README](../README.md#views-as-blocks)). This is the row under the heading: a search field, or the folders as chips, in [Moi](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/folio/folio/view.moi) and in [`folio.ae`](folio.ae):

```scheme
(defview choices [locale key options selected action]
  (apply view/row key 1 'center
    (map (fn [item]
        (ui/chip (folder-label locale item) (key item) (type-style :caption)
          (selected (equal? item selected)) (on-click (action item))))
      (ordered locale options))))

(view/size #f 52
  (if search? (ui/search-field (message m.locale 'query)
      (key :query) (value q) (on-change (state/event-fn :search)))
    (choices m.locale 'folders (cons "All" folders) q (state/event-fn :filter))))
```

```aether
size(fill(), fixed(52.0)) {
    if search {
        search_field("query", message_(m.locale, "query"), q.s, msg("search"))
    } else {
        locale = m.locale
        options = make([]string, 0)
        options.push("All")
        for r1 in app_folders { options.push(r1) }
        row("folders", 1.0, "center") {
            for item in moi_i18n.orient(locale, options) {
                type_style("caption") {
                    chip(item, folder_label(locale, item), same_part(text_part(item), q), msg_s("filter", item))
                }
            }
        }
    }
}
```

The order of a row's children is the order its block makes them in, so right-to-left is not a setting here but a loop over a list that [`moi_i18n`](../packages/moi_i18n/module.ae) has turned round: in Persian the same `for` adds the chips from the other end. Moi's `choices` is handed a function, the action, so the translator wrote it out where it is called, inside the `else`.

## Running it

From the root of this repository:

```sh
./port.sh folio
```

```sh
folio/build/folio
```

The first translates Moi's source, builds it and checks it; the second opens the window. To build it without the check, which is the slow part, `./port.sh --skipTests folio`: the port is then built and not held to Moi's. What `port.sh` needs is in [the ports' README](../README.md#running-it), and the `sqlite3` command besides. Moi's `./moi deps` finds `moi-i18n` for Moi's side of the check, as it does for any Moi project that pins it.

Choose a folder, or **Search**; open a note, change it, move it with the button that names its folder, and **Save**. **فا** and **EN** change the language. `ports/aether/folio/build/folio --open moi-folio://note/2` opens at the note from Yazd.

## Where it keeps its notes

Where Moi's does: `folio.db`, an SQLite file, in `data` of the user's own preferences directory, `~/Library/Application Support/moi/Folio/` on macOS, or of the directory of another name if `FOLIO_STORE` gives one. The first launch puts three notes in it. A note is written when it is saved, and with it where the reader then is; a change that is not saved yet is written a third of a second after the last one, so that the app opens again in the middle of it.

The file is opened, brought up to date and written on a thread of Aether's `std.worker`, one piece of work at a time in the order it was asked for, as Moi's is on its worker.

## How it is checked

`port.sh` runs Moi's own app, with no window, and the port through the same 190 steps, and compares what each has on screen after every one: each element's place, size, state and name, and what each card paints. They must be the same to the letter. The steps are the `taps` of [`port.inc`](port.inc), and six runs more that each start from a notebook kept before: one with a note open and not saved ([`fixtures-kept/`](fixtures-kept/)), one left on the Search tab ([`fixtures-search/`](fixtures-search/)), two whose place can not be gone back to ([`fixtures-stale/`](fixtures-stale/), [`fixtures-torn/`](fixtures-torn/)), one of a later Folio ([`fixtures-newer/`](fixtures-newer/)) and a file that is no notebook ([`fixtures-broken/`](fixtures-broken/)). A notebook there is the SQL that makes it, which the `sqlite3` command is given.

The two notebooks are compared after every step too, but not byte for byte: SQLite writes its own version into a file, and Moi's is not Aether's. What is in them is compared, every table and row as `sqlite3`'s `.dump` says it, and the version of the schema; the place the reader was at is a row of text, which must be the same to the letter.

Nothing of the user's is touched. Each side is given a home of its own for the run (`CFFIXED_USER_HOME`, which macOS's CoreFoundation and so SDL take for the home, and `XDG_DATA_HOME` elsewhere) and the name `check` to keep its notebook by.

A step that begins `&` is what Moi's host tells an app: `&pause`, `&resume`, `&stop`, and `&open-url=` with a link.

Not covered here, beside what is in [the ports' README](../CHECK.md):

- In a window the port is told that it is put aside, taken up again and closed, and is handed a link of its scheme (`moi-folio`) as it starts or while it runs, by aether-ui's `on_app_pause`, `on_app_resume`, `window_on_close` and `on_open_link`. These were tried through aether-ui's test driver with no window on screen: a link opened its note, and a pause and a close each wrote the draft at once. They were not tried with a real minimise, or with a link from the system, which comes only to a packaged app that has registered the scheme (aether-ui's `docs/guide/app-links.md`); `--open` still takes one as the program starts. In the check all are steps, and are the same from both.
- A save that fails, and a draft that can not be written: nothing in the check makes SQLite fail once the notebook is open. A notebook that can not be opened at all is in it, twice.
- `FOLIO_STORE` naming what is no name. Both refuse it; the check has one name for every run.
- Upper case of anything but A to Z, which a card's folder is written in: Aether's library has no word for it, and Folio's three folders need none.
- A line with Persian in it is drawn in a window by the system's own text, in the order a reader of Persian would have it, and so a Latin word in it is not in Open Sans. The check has no window.
- A list too long to ask every row its key (over 2,048 rows): when its rows become others while it is scrolled, the row at the top is taken to be where it was by its number.

## The picture

```sh
CFFIXED_USER_HOME=$(mktemp -d) ./shot.sh folio wait wait
```

[`shot.sh`](../shot.sh) runs the port with no window and asks aether-ui's test driver for a screenshot. The home is one made for the picture, so that the notebook is new and nobody's own is opened.
