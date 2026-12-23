# Form

A form: a name, a checkbox and a reset. Enter submits it. An empty name is refused with an error under the field, and a good one is saved by a timer of 0.6 seconds, during which the form says it is saving and can still be typed in.

Ported to [Aether](https://github.com/aether-lang-dev/aether) from Mohammadreza Hajianpour's [Moi](https://github.com/aether-lang-dev/ported-moi-apps/tree/main), where it is [`examples/form.moi`](https://github.com/aether-lang-dev/ported-moi-apps/blob/main/examples/form.moi) in Chez Scheme.

![Form, the Aether port](screenshot.png)

The port, with the checkbox ticked.

| | |
|---|---|
| Moi's source | [`examples/form.moi`](https://github.com/aether-lang-dev/ported-moi-apps/blob/main/examples/form.moi) |
| The port | [`form.ae`](form.ae), written by [the translator](../../../tools/aether.ss) and not by hand |
| What the translator is told | [`port.inc`](port.inc): the source, the window's title, and the steps of the check |
| Checked | 9 steps, the same from both: see below |

## Running it

From the root of this repository:

```sh
ports/aether/port.sh form
```

```sh
ports/aether/form/build/form
```

The first translates Moi's source, builds it and checks it; the second opens the window. What `port.sh` needs is in [the ports' README](../README.md#running-it).

Type a name, press Enter, and press Enter on an empty field.

## How it is checked

`port.sh` runs Moi's own app, with no window, and the port through the same 9 steps, and compares what each has on screen after every one: each element's place, size, state and name. They must be the same to the letter. The steps are the `taps` of [`port.inc`](port.inc). What this does not cover is in [the ports' README](../README.md).

## The picture

```sh
ports/aether/shot.sh form 46,343
```

[`shot.sh`](../shot.sh) runs the port with no window and asks aether-ui's test driver for a screenshot.
