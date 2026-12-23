# Tally

Counts the words of a text file, the rows of a CSV, or the files in a folder, and saves the counts as text, CSV or PDF. **Pop out report** opens a second window that follows what is counted next.

Ported to [Aether](https://github.com/aether-lang-dev/aether) from Mohammadreza Hajianpour's [Moi](https://github.com/aether-lang-dev/ported-moi-apps/tree/main), where it is [`examples/tally/main.moi`](https://github.com/aether-lang-dev/ported-moi-apps/blob/main/examples/tally/main.moi) in Chez Scheme.

![Tally, the Aether port](screenshot.png)

The port, after counting [`fixtures/words.txt`](fixtures/words.txt).

| | |
|---|---|
| Moi's source | [`examples/tally/main.moi`](https://github.com/aether-lang-dev/ported-moi-apps/blob/main/examples/tally/main.moi) |
| Moi's own notes | [`examples/tally/README.md`](https://github.com/aether-lang-dev/ported-moi-apps/blob/main/examples/tally/README.md) |
| The port | [`tally.ae`](tally.ae), written by [the translator](../../../tools/aether.ss) and not by hand |
| What the translator is told | [`port.inc`](port.inc): the source, the window's title, and the steps of the check |
| Packages | Moi's `moi-csv`, `moi-datetime` and `moi-pdf`, ported to Aether in [`moi_csv/`](moi_csv/), [`moi_datetime/`](moi_datetime/) and [`moi_pdf/`](moi_pdf/). |
| Checked | 71 steps, the same from both: see below |

## Running it

From the root of this repository:

```sh
ports/aether/port.sh tally
```

```sh
ports/aether/tally/build/tally
```

The first translates Moi's source, builds it and checks it; the second opens the window. What `port.sh` needs is in [the ports' README](../README.md#running-it).

Choose **Text**, **CSV** or **Folder**; there are files to count in [`fixtures/`](fixtures/). Then save a report.

## How it is checked

`port.sh` runs Moi's own app, with no window, and the port through the same 71 steps, and compares what each has on screen after every one: each element's place, size, state and name. They must be the same to the letter. So must the files each writes, byte for byte. The steps are the `taps` of [`port.inc`](port.inc). What this does not cover is in [the ports' README](../README.md).

## The picture

```sh
ports/aether/shot.sh tally open=$PWD/ports/aether/tally/fixtures/words.txt 69,151 wait wait
```

[`shot.sh`](../shot.sh) runs the port with no window and asks aether-ui's test driver for a screenshot.
