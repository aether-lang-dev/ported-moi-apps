# List

A lazy list of 10,000 rows. Only the rows in view are built, and the heading names the row that was picked.

Ported to [Aether](https://github.com/aether-lang-dev/aether) from Mohammadreza Hajianpour's [Moi](https://github.com/aether-lang-dev/ported-moi-apps/tree/main), where it is [`examples/list.moi`](https://github.com/aether-lang-dev/ported-moi-apps/blob/main/examples/list.moi) in Chez Scheme.

![List, the Aether port](screenshot.png)

The port, with row 3 picked.

| | |
|---|---|
| Moi's source | [`examples/list.moi`](https://github.com/aether-lang-dev/ported-moi-apps/blob/main/examples/list.moi) |
| The port | [`list.ae`](list.ae), written by [the translator](../../../tools/aether.ss) and not by hand |
| What the translator is told | [`port.inc`](port.inc): the source, the window's title, and the steps of the check |
| Checked | 4 steps, the same from both: see below |

## Running it

From the root of this repository:

```sh
ports/aether/port.sh list
```

```sh
ports/aether/list/build/list
```

The first translates Moi's source, builds it and checks it; the second opens the window. What `port.sh` needs is in [the ports' README](../README.md#running-it).

Scroll, and pick a row.

## How it is checked

`port.sh` runs Moi's own app, with no window, and the port through the same 4 steps, and compares what each has on screen after every one: each element's place, size, state and name. They must be the same to the letter. The steps are the `taps` of [`port.inc`](port.inc). What this does not cover is in [the ports' README](../README.md).

## The picture

```sh
ports/aether/shot.sh list 180,237
```

[`shot.sh`](../shot.sh) runs the port with no window and asks aether-ui's test driver for a screenshot.
