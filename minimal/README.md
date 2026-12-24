# Minimal

A counter: a label and a button that adds one. It is the smallest whole Moi app, a model, an `update` and a view.

Ported to [Aether](https://github.com/aether-lang-dev/aether) from Mohammadreza Hajianpour's [Moi](https://github.com/aether-lang-dev/ported-moi-apps/tree/upstream), where it is [`examples/minimal.moi`](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/minimal.moi) in Chez Scheme.

![Minimal, the Aether port](screenshot.png)

The port, after three presses.

| | |
|---|---|
| Moi's source | [`examples/minimal.moi`](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/minimal.moi) |
| The port | [`minimal.ae`](minimal.ae), written by [the translator](../tools/aether.ss) and not by hand |
| What the translator is told | [`port.inc`](port.inc): the source, the window's title, and the steps of the check |
| Checked | 3 steps, the same from both: see below |

## The view, as blocks

A view here is nested blocks that read as a description of the screen and are code that runs: the style aether-ui calls a [DSL with Scope](https://github.com/aether-lang-dev/aether-ui/blob/main/docs/guide/dsl-with-scope.md) ([more in the ports' README](../README.md#views-as-blocks)). This is the whole view, in [Moi](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/minimal.moi) and in [`minimal.ae`](minimal.ae):

```scheme
(defview view [count]
  (view/inset :page 20
    (ui/column (options (gap :md))
      (ui/spacer)
      (ui/text (format "Count  ~a" count))
      (ui/button "Add one" (on-click '(increment)))
      (ui/spacer))))
```

```aether
view(count: int) {
    inset("page", 20.0) {
        column("column", space("md"), "center") {
            spacer("spacer#0")
            label("text#0", "Count  ${count}")
            button("button#0", "Add one", msg("increment"))
            spacer("spacer#1")
        }
    }
}
```

This is the style at its smallest: `inset` makes an element and runs its block inside it, `column` does the same one level in, and the four calls in the column's block are its children, in order, with no parent handed to any of them. The names Moi gives its elements by itself (`text#0`, `spacer#1`) are written out, since the check compares them.

## Running it

From the root of this repository:

```sh
./port.sh minimal
```

```sh
minimal/build/minimal
```

The first translates Moi's source, builds it and checks it; the second opens the window. To build it without the check, which is the slow part, `./port.sh --skipTests minimal`: the port is then built and not held to Moi's. What `port.sh` needs is in [the ports' README](../README.md#running-it).

Press **Add one**.

## How it is checked

`port.sh` runs Moi's own app, with no window, and the port through the same 3 steps, and compares what each has on screen after every one: each element's place, size, state and name. They must be the same to the letter. The steps are the `taps` of [`port.inc`](port.inc). What this does not cover is in [the ports' README](../CHECK.md).

## The picture

```sh
./shot.sh minimal 180,342 180,342 180,342
```

[`shot.sh`](../shot.sh) runs the port with no window and asks aether-ui's test driver for a screenshot.
