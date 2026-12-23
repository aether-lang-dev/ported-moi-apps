# Signals

A counter kept in a signal, not in the model. In Moi the button's caption is a computed value that follows the signal, and the button a memo that is built again only when the caption changes. In the port the signal is a module `var`, the computed value a function, and the whole view is described again after every message.

Ported to [Aether](https://github.com/aether-lang-dev/aether) from Mohammadreza Hajianpour's [Moi](https://github.com/aether-lang-dev/ported-moi-apps/tree/main), where it is [`examples/signals.moi`](https://github.com/aether-lang-dev/ported-moi-apps/blob/main/examples/signals.moi) in Chez Scheme.

![Signals, the Aether port](screenshot.png)

The port, after four presses.

| | |
|---|---|
| Moi's source | [`examples/signals.moi`](https://github.com/aether-lang-dev/ported-moi-apps/blob/main/examples/signals.moi) |
| The port | [`signals.ae`](signals.ae), written by [the translator](../../../tools/aether.ss) and not by hand |
| What the translator is told | [`port.inc`](port.inc): the source, the window's title, and the steps of the check |
| Checked | 3 steps, the same from both: see below |

## Running it

From the root of this repository:

```sh
ports/aether/port.sh signals
```

```sh
ports/aether/signals/build/signals
```

The first translates Moi's source, builds it and checks it; the second opens the window. What `port.sh` needs is in [the ports' README](../README.md#running-it).

Press the button.

## How it is checked

`port.sh` runs Moi's own app, with no window, and the port through the same 3 steps, and compares what each has on screen after every one: each element's place, size, state and name. They must be the same to the letter. The steps are the `taps` of [`port.inc`](port.inc). What this does not cover is in [the ports' README](../README.md).

## The picture

```sh
ports/aether/shot.sh signals 180,342 180,342 180,342 180,342
```

[`shot.sh`](../shot.sh) runs the port with no window and asks aether-ui's test driver for a screenshot.
