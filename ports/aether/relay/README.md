# Relay

Counts the primes up to one million on two threads that send their batches to one inbox. Only `update`, on the app's own thread, touches the model. A run can be cancelled and started again, and a batch from a cancelled run is not counted.

Ported to [Aether](https://github.com/aether-lang-dev/aether) from Mohammadreza Hajianpour's [Moi](https://github.com/aether-lang-dev/ported-moi-apps/tree/main), where it is [`examples/relay/main.moi`](https://github.com/aether-lang-dev/ported-moi-apps/blob/main/examples/relay/main.moi) in Chez Scheme.

![Relay, the Aether port](screenshot.png)

The port, after a whole run.

| | |
|---|---|
| Moi's source | [`examples/relay/main.moi`](https://github.com/aether-lang-dev/ported-moi-apps/blob/main/examples/relay/main.moi) |
| Moi's own notes | [`examples/relay/README.md`](https://github.com/aether-lang-dev/ported-moi-apps/blob/main/examples/relay/README.md) |
| The port | [`relay.ae`](relay.ae), written by [the translator](../../../tools/aether.ss) and not by hand |
| What the translator is told | [`port.inc`](port.inc): the source, the window's title, and the steps of the check |
| Packages | Moi's `moi-channels`, which `port.sh` has Moi's own tools fetch for Moi's side of the check. |
| Checked | 7 steps, the same from both: see below |

## Running it

From the root of this repository:

```sh
ports/aether/port.sh relay
```

```sh
ports/aether/relay/build/relay
```

The first translates Moi's source, builds it and checks it; the second opens the window. What `port.sh` needs is in [the ports' README](../README.md#running-it).

Press **Count primes**. A whole run finds 78,498. Press **Cancel** part way through, and start again.

## How it is checked

`port.sh` runs Moi's own app, with no window, and the port through the same 7 steps, and compares what each has on screen after every one: each element's place, size, state and name. They must be the same to the letter. The steps are the `taps` of [`port.inc`](port.inc). What this does not cover is in [the ports' README](../README.md).

## The picture

```sh
ports/aether/shot.sh relay 180,210 wait wait wait
```

[`shot.sh`](../shot.sh) runs the port with no window and asks aether-ui's test driver for a screenshot.
