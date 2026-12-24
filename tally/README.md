# Tally

Counts the words of a text file, the rows of a CSV, or the files in a folder, and saves the counts as text, CSV or PDF. **Pop out report** opens a second window that follows what is counted next.

Ported to [Aether](https://github.com/aether-lang-dev/aether) from Mohammadreza Hajianpour's [Moi](https://github.com/aether-lang-dev/ported-moi-apps/tree/upstream), where it is [`examples/tally/main.moi`](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/tally/main.moi) in Chez Scheme.

![Tally, the Aether port](screenshot.png)

The port, after counting [`fixtures/words.txt`](fixtures/words.txt).

| | |
|---|---|
| Moi's source | [`examples/tally/main.moi`](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/tally/main.moi) |
| Moi's own notes | [`examples/tally/README.md`](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/tally/README.md) |
| The port | [`tally.ae`](tally.ae), written by [the translator](../tools/aether.ss) and not by hand |
| What the translator is told | [`port.inc`](port.inc): the source, the window's title, and the steps of the check |
| Packages | Moi's `moi-csv`, `moi-datetime` and `moi-pdf`, ported to Aether in [`moi_csv/`](moi_csv/), [`moi_datetime/`](moi_datetime/) and [`moi_pdf/`](moi_pdf/). |
| Checked | 71 steps, the same from both: see below |

## The view, as blocks

A view here is nested blocks that read as a description of the screen and are code that runs: the style aether-ui calls a [DSL with Scope](https://github.com/aether-lang-dev/aether-ui/blob/main/docs/guide/dsl-with-scope.md) ([more in the ports' README](../README.md#views-as-blocks)). This is the save buttons and what is under them, in [Moi](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/tally/main.moi) and in [`tally.ae`](tally.ae):

```scheme
(view/disabled (or s.mode (not s.summary))
  (view/column :formats 8 :center
    (view/label :export "Save report")
    (view/row :save-options 8 :center
      (view/button :save "TXT" '(choose save))
      (view/button :csv "CSV" '(choose csv))
      (view/selected #t (view/button :pdf "PDF" '(choose pdf))))))
(if (system/supports? 'multiple-windows)
  (view/disabled (not s.summary)
    (view/text-button 'preview (if s.preview "Close preview" "Pop out report") '(preview)))
  (view/label 'hint "Counts stay on your device"))
```

```aether
disabled(s.mode != none || s.summary == none) {
    column("formats", 8.0, "center") {
        label("export", "Save report")
        row("save-options", 8.0, "center") {
            button("save", "TXT", msg_s("choose", "save"))
            button("csv", "CSV", msg_s("choose", "csv"))
            selected(true) {
                button("pdf", "PDF", msg_s("choose", "pdf"))
            }
        }
    }
}
if supports("multiple-windows") {
    disabled(s.summary == none) {
        text_button("preview", if s.preview != none { "Close preview" } else { "Pop out report" }, msg("preview"))
    }
} else {
    label("hint", "Counts stay on your device")
}
```

One `disabled` block turns off the label and all three buttons under it while a count is running or there is nothing to save, and `selected` picks out one button of the row. The `if` asks the system a question while the view is being built: where there can be a second window there is a button for it, and elsewhere a line of text.

## Running it

From the root of this repository:

```sh
./port.sh tally
```

```sh
tally/build/tally
```

The first translates Moi's source, builds it and checks it; the second opens the window. To build it without the check, which is the slow part, `./port.sh --skipTests tally`: the port is then built and not held to Moi's. What `port.sh` needs is in [the ports' README](../README.md#running-it).

Choose **Text**, **CSV** or **Folder**; there are files to count in [`fixtures/`](fixtures/). Then save a report.

## How it is checked

`port.sh` runs Moi's own app, with no window, and the port through the same 71 steps, and compares what each has on screen after every one: each element's place, size, state and name. They must be the same to the letter. So must the files each writes, byte for byte. The steps are the `taps` of [`port.inc`](port.inc). What this does not cover is in [the ports' README](../CHECK.md).

## The picture

```sh
./shot.sh tally open=$PWD/ports/aether/tally/fixtures/words.txt 69,151 wait wait
```

[`shot.sh`](../shot.sh) runs the port with no window and asks aether-ui's test driver for a screenshot.
