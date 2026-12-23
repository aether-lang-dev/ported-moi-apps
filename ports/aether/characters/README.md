# Characters

Type or paste text and it counts graphemes and code points, on a worker that starts 180 ms after the last edit. The text it opens with has an e with a combining accent and a hand with a skin tone: each is one grapheme and two code points. A long run of code points scrolls by.

Ported to [Aether](https://github.com/aether-lang-dev/aether) from Mohammadreza Hajianpour's [Moi](https://github.com/aether-lang-dev/ported-moi-apps/tree/main), where it is [`examples/characters/main.moi`](https://github.com/aether-lang-dev/ported-moi-apps/blob/main/examples/characters/main.moi) in Chez Scheme.

![Characters, the Aether port](screenshot.png)

The port, as it opens.

| | |
|---|---|
| Moi's source | [`examples/characters/main.moi`](https://github.com/aether-lang-dev/ported-moi-apps/blob/main/examples/characters/main.moi) |
| Moi's own notes | [`examples/characters/README.md`](https://github.com/aether-lang-dev/ported-moi-apps/blob/main/examples/characters/README.md) |
| The port | [`characters.ae`](characters.ae), written by [the translator](../../../tools/aether.ss) and not by hand |
| What the translator is told | [`port.inc`](port.inc): the source, the window's title, and the steps of the check |
| Checked | 17 steps, the same from both: see below |

## Running it

From the root of this repository:

```sh
ports/aether/port.sh characters
```

```sh
ports/aether/characters/build/characters
```

The first translates Moi's source, builds it and checks it; the second opens the window. What `port.sh` needs is in [the ports' README](../README.md#running-it).

Type in the field, and press **Clear**, which cancels the timer and the count.

## How it is checked

`port.sh` runs Moi's own app, with no window, and the port through the same 17 steps, and compares what each has on screen after every one: each element's place, size, state and name. They must be the same to the letter. The steps are the `taps` of [`port.inc`](port.inc). What this does not cover is in [the ports' README](../README.md).

## The picture

```sh
ports/aether/shot.sh characters
```

[`shot.sh`](../shot.sh) runs the port with no window and asks aether-ui's test driver for a screenshot.
