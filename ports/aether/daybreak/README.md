# Daybreak

A daily planner, and the largest of Moi's examples: tasks with dates, times and priorities, a calendar, sheets to edit and to organize, a sky that the app paints itself and that changes with the theme, a sound when a task is completed, and a file the tasks are kept in.

Ported to [Aether](https://github.com/aether-lang-dev/aether) from Mohammadreza Hajianpour's [Moi](https://github.com/aether-lang-dev/ported-moi-apps/tree/main), where it is [`examples/daybreak/main.moi`](https://github.com/aether-lang-dev/ported-moi-apps/blob/main/examples/daybreak/main.moi) in Chez Scheme.

![Daybreak, the Aether port](screenshot.png)

The port, with the tasks of [`fixtures-shot/`](fixtures-shot/).

| | |
|---|---|
| Moi's source | [`examples/daybreak/main.moi`](https://github.com/aether-lang-dev/ported-moi-apps/blob/main/examples/daybreak/main.moi) |
| Moi's own notes | [`examples/daybreak/README.md`](https://github.com/aether-lang-dev/ported-moi-apps/blob/main/examples/daybreak/README.md) |
| The port | [`daybreak.ae`](daybreak.ae), written by [the translator](../../../tools/aether.ss) and not by hand |
| What the translator is told | [`port.inc`](port.inc): the source, the window's title, and the steps of the check |
| Packages | Moi's `moi-forms` and `moi-sound`, ported to Aether in [`moi_forms/`](moi_forms/) and [`moi_sound/`](moi_sound/). |
| Checked | 117 steps, the same from both: see below |

## Running it

From the root of this repository:

```sh
ports/aether/port.sh daybreak
```

```sh
ports/aether/daybreak/build/daybreak
```

The first translates Moi's source, builds it and checks it; the second opens the window. What `port.sh` needs is in [the ports' README](../README.md#running-it).

Tap the date for the calendar, the sun for night, the sliders to sort and filter, and **Add task**.

## Where it keeps its tasks

Where Moi's does: the user's own preferences directory, `~/Library/Application Support/moi/Daybreak/` on macOS, unless `DAYBREAK_DATA` names a directory that is there already. The first launch adds five examples to the day.

It finds its pictures, fonts and sound in `examples/daybreak/assets` of the Moi checkout, which is `upstream/` at the root of this repository unless `MOI_ROOT` named another when it was built.

The check also opens three kept files: a good one ([`fixtures-kept/`](fixtures-kept/)), a damaged one ([`fixtures-damaged/`](fixtures-damaged/)) and none ([`fixtures-lost/`](fixtures-lost/)).

## How it is checked

`port.sh` runs Moi's own app, with no window, and the port through the same 117 steps, and compares what each has on screen after every one: each element's place, size, state and name. They must be the same to the letter. So must the files each writes, byte for byte. The steps are the `taps` of [`port.inc`](port.inc). What this does not cover is in [the ports' README](../README.md).

## The picture

```sh
cp -R ports/aether/daybreak/fixtures-shot /tmp/daybreak-shot
DAYBREAK_DATA=/tmp/daybreak-shot MOI_CLOCK=1798027200 ports/aether/shot.sh daybreak wait wait wait
```

[`shot.sh`](../shot.sh) runs the port with no window and asks aether-ui's test driver for a screenshot. `MOI_CLOCK` is the day those tasks are for.
