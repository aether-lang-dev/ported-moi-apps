# Tasks

Three tasks with checkboxes and stars, a count of those done, and a button that reverses their order. Each card is keyed by its task, so a star moves with its task when the order turns round.

Ported to [Aether](https://github.com/aether-lang-dev/aether) from Mohammadreza Hajianpour's [Moi](https://github.com/aether-lang-dev/ported-moi-apps/tree/main), where it is [`examples/tasks/main.moi`](https://github.com/aether-lang-dev/ported-moi-apps/blob/main/examples/tasks/main.moi) in Chez Scheme.

![Tasks, the Aether port](screenshot.png)

The port, as it opens.

| | |
|---|---|
| Moi's source | [`examples/tasks/main.moi`](https://github.com/aether-lang-dev/ported-moi-apps/blob/main/examples/tasks/main.moi) |
| Moi's own notes | [`examples/tasks/README.md`](https://github.com/aether-lang-dev/ported-moi-apps/blob/main/examples/tasks/README.md) |
| The port | [`tasks.ae`](tasks.ae), written by [the translator](../../../tools/aether.ss) and not by hand |
| What the translator is told | [`port.inc`](port.inc): the source, the window's title, and the steps of the check |
| Checked | 4 steps, the same from both: see below |

## Running it

From the root of this repository:

```sh
ports/aether/port.sh tasks
```

```sh
ports/aether/tasks/build/tasks
```

The first translates Moi's source, builds it and checks it; the second opens the window. What `port.sh` needs is in [the ports' README](../README.md#running-it).

Check **Sketch** and the count changes. Star **Read**, then press **Reverse order**.

## How it is checked

`port.sh` runs Moi's own app, with no window, and the port through the same 4 steps, and compares what each has on screen after every one: each element's place, size, state and name. They must be the same to the letter. The steps are the `taps` of [`port.inc`](port.inc). What this does not cover is in [the ports' README](../README.md).

## The picture

```sh
ports/aether/shot.sh tasks
```

[`shot.sh`](../shot.sh) runs the port with no window and asks aether-ui's test driver for a screenshot.
