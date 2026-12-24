# Relay

Counts the primes up to one million on two threads that send their batches to one inbox. Only `update`, on the app's own thread, touches the model. A run can be cancelled and started again, and a batch from a cancelled run is not counted.

Ported to [Aether](https://github.com/aether-lang-dev/aether) from Mohammadreza Hajianpour's [Moi](https://github.com/aether-lang-dev/ported-moi-apps/tree/upstream), where it is [`examples/relay/main.moi`](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/relay/main.moi) in Chez Scheme.

![Relay, the Aether port](screenshot.png)

The port, after a whole run.

| | |
|---|---|
| Moi's source | [`examples/relay/main.moi`](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/relay/main.moi) |
| Moi's own notes | [`examples/relay/README.md`](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/relay/README.md) |
| The port | [`relay.ae`](relay.ae), written by [the translator](../tools/aether.ss) and not by hand |
| What the translator is told | [`port.inc`](port.inc): the source, the window's title, and the steps of the check |
| Packages | Moi's `moi-channels`, which `port.sh` has Moi's own tools fetch for Moi's side of the check. |
| Checked | 7 steps, the same from both: see below |

## The view, as blocks

A view here is nested blocks that read as a description of the screen and are code that runs: the style aether-ui calls a [DSL with Scope](https://github.com/aether-lang-dev/aether-ui/blob/main/docs/guide/dsl-with-scope.md) ([more in the ports' README](../README.md#views-as-blocks)). This is the report, in [Moi](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/relay/main.moi) and in [`relay.ae`](relay.ae):

```scheme
(view/column 'report 14 'center
  (view/type-style 'title (view/label 'title "Primes up to 1,000,000"))
  (view/type-style 'display (view/label 'total (number->string p.primes)))
  (view/label 'status
    (case p.state
      [(ready) "Two threads · one inbox"]
      [(done) "Finished"]
      [(cancelled) "Stopped"]
      [else (format "~a of ~a batches" p.received count/batches)]))
  (if (eq? p.state 'working)
    (view/button 'cancel "Cancel" '(cancel))
    (view/selected #t (view/button 'count "Count primes" '(count)))))
```

```aether
column("report", 14.0, "center") {
    type_style("title") {
        label("title", "Primes up to 1,000,000")
    }
    type_style("display") {
        label("total", "${p.primes}")
    }
    label("status", if p.state == "ready" { "Two threads · one inbox" } else { if p.state == "done" { "Finished" } else { if p.state == "cancelled" { "Stopped" } else { "${p.received} of ${app_batches} batches" } } })
    if p.state == "working" {
        button("cancel", "Cancel", msg("cancel"))
    } else {
        selected(true) {
            button("count", "Count primes", msg("count"))
        }
    }
}
```

The view is run again after every message, one for each batch the two threads send. Nothing is kept between runs but the model, `p`: the blocks describe the screen from it each time, and the `if` decides whether the button that is built is Cancel or Count primes.

## Running it

From the root of this repository:

```sh
./port.sh relay
```

```sh
relay/build/relay
```

The first translates Moi's source, builds it and checks it; the second opens the window. To build it without the check, which is the slow part, `./port.sh --skipTests relay`: the port is then built and not held to Moi's. What `port.sh` needs is in [the ports' README](../README.md#running-it).

Press **Count primes**. A whole run finds 78,498. Press **Cancel** part way through, and start again.

## How it is checked

`port.sh` runs Moi's own app, with no window, and the port through the same 7 steps, and compares what each has on screen after every one: each element's place, size, state and name. They must be the same to the letter. The steps are the `taps` of [`port.inc`](port.inc). What this does not cover is in [the ports' README](../CHECK.md).

## The picture

```sh
./shot.sh relay 180,210 wait wait wait
```

[`shot.sh`](../shot.sh) runs the port with no window and asks aether-ui's test driver for a screenshot.
