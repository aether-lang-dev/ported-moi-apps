# Minimal

A counter: a label and a button that adds one. It is the smallest whole Moi app, a model, an `update` and a view.

Ported to [Aether](https://github.com/aether-lang-dev/aether) from Mohammadreza Hajianpour's [Moi](https://github.com/aether-lang-dev/ported-moi-apps/tree/main), where it is [`examples/minimal.moi`](https://github.com/aether-lang-dev/ported-moi-apps/blob/main/examples/minimal.moi) in Chez Scheme.

![Minimal, the Aether port](screenshot.png)

The port, after three presses.

| | |
|---|---|
| Moi's source | [`examples/minimal.moi`](https://github.com/aether-lang-dev/ported-moi-apps/blob/main/examples/minimal.moi) |
| The port | [`minimal.ae`](minimal.ae), written by [the translator](../../../tools/aether.ss) and not by hand |
| What the translator is told | [`port.inc`](port.inc): the source, the window's title, and the steps of the check |
| Checked | 3 steps, the same from both: see below |

## Running it

From the root of this repository:

```sh
ports/aether/port.sh minimal
```

```sh
ports/aether/minimal/build/minimal
```

The first translates Moi's source, builds it and checks it; the second opens the window. What `port.sh` needs is in [the ports' README](../README.md#running-it).

Press **Add one**.

## How it is checked

`port.sh` runs Moi's own app, with no window, and the port through the same 3 steps, and compares what each has on screen after every one: each element's place, size, state and name. They must be the same to the letter. The steps are the `taps` of [`port.inc`](port.inc). What this does not cover is in [the ports' README](../README.md).

## The picture

```sh
ports/aether/shot.sh minimal 180,342 180,342 180,342
```

[`shot.sh`](../shot.sh) runs the port with no window and asks aether-ui's test driver for a screenshot.
