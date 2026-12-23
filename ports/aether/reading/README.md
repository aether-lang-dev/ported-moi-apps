# Reading

A reading log: a light and a dark theme, a switch that keeps the screen awake, radios for pages or minutes, a slider, a progress bar and a button. Every control works from the keyboard.

Ported to [Aether](https://github.com/aether-lang-dev/aether) from Mohammadreza Hajianpour's [Moi](https://github.com/aether-lang-dev/ported-moi-apps/tree/main), where it is [`examples/reading.moi`](https://github.com/aether-lang-dev/ported-moi-apps/blob/main/examples/reading.moi) in Chez Scheme.

![Reading, the Aether port](screenshot.png)

The port, as it opens.

| | |
|---|---|
| Moi's source | [`examples/reading.moi`](https://github.com/aether-lang-dev/ported-moi-apps/blob/main/examples/reading.moi) |
| The port | [`reading.ae`](reading.ae), written by [the translator](../../../tools/aether.ss) and not by hand |
| What the translator is told | [`port.inc`](port.inc): the source, the window's title, and the steps of the check |
| Checked | 19 steps, the same from both: see below |

## Running it

From the root of this repository:

```sh
ports/aether/port.sh reading
```

```sh
ports/aether/reading/build/reading
```

The first translates Moi's source, builds it and checks it; the second opens the window. What `port.sh` needs is in [the ports' README](../README.md#running-it).

Turn on **Dark theme**, drag the slider, and move about with Tab and the arrow keys.

## How it is checked

`port.sh` runs Moi's own app, with no window, and the port through the same 19 steps, and compares what each has on screen after every one: each element's place, size, state and name. They must be the same to the letter. The steps are the `taps` of [`port.inc`](port.inc). What this does not cover is in [the ports' README](../README.md).

## The picture

```sh
ports/aether/shot.sh reading
```

[`shot.sh`](../shot.sh) runs the port with no window and asks aether-ui's test driver for a screenshot.
