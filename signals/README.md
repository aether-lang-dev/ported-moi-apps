# Signals

A counter kept in a signal, not in the model. In Moi the button's caption is a computed value that follows the signal, and the button a memo that is built again only when the caption changes. In the port the signal is a module `var`, the computed value a function, and the whole view is described again after every message.

Ported to [Aether](https://github.com/aether-lang-dev/aether) from Mohammadreza Hajianpour's [Moi](https://github.com/aether-lang-dev/ported-moi-apps/tree/upstream), where it is [`examples/signals.moi`](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/signals.moi) in Chez Scheme.

![Signals, the Aether port](screenshot.png)

The port, after four presses.

| | |
|---|---|
| Moi's source | [`examples/signals.moi`](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/signals.moi) |
| The port | [`signals.ae`](signals.ae), written by [the translator](../tools/aether.ss) and not by hand |
| What the translator is told | [`port.inc`](port.inc): the source, the window's title, and the steps of the check |
| Checked | 3 steps, the same from both: see below |

## The view, as blocks

A view here is nested blocks that read as a description of the screen and are code that runs: the style aether-ui calls a [DSL with Scope](https://github.com/aether-lang-dev/aether-ui/blob/main/docs/guide/dsl-with-scope.md) ([more in the ports' README](../README.md#views-as-blocks)). This is the whole view, in [Moi](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/signals.moi) and in [`signals.ae`](signals.ae):

```scheme
(defmemo counter []
  (ui/button @caption (on-click '(increment))))

(defview page [heading]
  (view/column :page 12 :center
    (view/spacer :top)
    (view/label :heading heading)
    (counter)
    (view/spacer :bottom)))
```

```aether
counter() {
    button("counter", caption(), msg("increment"))
}
page(heading: string) {
    column("page", 12.0, "center") {
        spacer("top")
        label("heading", heading)
        counter()
        spacer("bottom")
    }
}
```

A part of a view is an ordinary function. `counter()` takes no parent and returns nothing: called inside the column's block, the button it makes lands in that column, between the heading and the spacer. Moi's computed `@caption` is a call, `caption()`.

## Running it

From the root of this repository:

```sh
./port.sh signals
```

```sh
signals/build/signals
```

The first translates Moi's source, builds it and checks it; the second opens the window. To build it without the check, which is the slow part, `./port.sh --skipTests signals`: the port is then built and not held to Moi's. What `port.sh` needs is in [the ports' README](../README.md#running-it).

Press the button.

## How it is checked

`port.sh` runs Moi's own app, with no window, and the port through the same 3 steps, and compares what each has on screen after every one: each element's place, size, state and name. They must be the same to the letter. The steps are the `taps` of [`port.inc`](port.inc). What this does not cover is in [the ports' README](../CHECK.md).

## The picture

```sh
./shot.sh signals 180,342 180,342 180,342 180,342
```

[`shot.sh`](../shot.sh) runs the port with no window and asks aether-ui's test driver for a screenshot.
