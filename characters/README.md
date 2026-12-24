# Characters

Type or paste text and it counts graphemes and code points, on a worker that starts 180 ms after the last edit. The text it opens with has an e with a combining accent and a hand with a skin tone: each is one grapheme and two code points. A long run of code points scrolls by.

Ported to [Aether](https://github.com/aether-lang-dev/aether) from Mohammadreza Hajianpour's [Moi](https://github.com/aether-lang-dev/ported-moi-apps/tree/upstream), where it is [`examples/characters/main.moi`](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/characters/main.moi) in Chez Scheme.

![Characters, the Aether port](screenshot.png)

The port, as it opens.

| | |
|---|---|
| Moi's source | [`examples/characters/main.moi`](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/characters/main.moi) |
| Moi's own notes | [`examples/characters/README.md`](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/characters/README.md) |
| The port | [`characters.ae`](characters.ae), written by [the translator](../tools/aether.ss) and not by hand |
| What the translator is told | [`port.inc`](port.inc): the source, the window's title, and the steps of the check |
| Checked | 20 steps, the same from both: see below |

## The view, as blocks

A view here is nested blocks that read as a description of the screen and are code that runs: the style aether-ui calls a [DSL with Scope](https://github.com/aether-lang-dev/aether-ui/blob/main/docs/guide/dsl-with-scope.md) ([more in the ports' README](../README.md#views-as-blocks)). This is the line of code points, which the app draws itself, in [Moi](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/characters/main.moi) and in [`characters.ae`](characters.ae):

```scheme
(defview code-line [page]
  (def codes page.codes)
  (defn paint [tree node]
    (let* [box (view/node-bounds node) w (layout/width box)
        text (canvas/measure-text 15 codes) overflow (- (layout/width text) w)
        dx (and page.ready? (view/marquee codes overflow))]
      (canvas/with ([clip box])
        (canvas/label (- (layout/x box) (or dx 0)) (layout/y box) 15 #x9bf1c9 codes))))
  (view/paint paint (view/label 'codes codes)))
```

```aether
code_line(page: Page) {
    codes = page.codes
    painted() callback |node: int| {
        box = node_bounds(node)
        canvas_clip(box)
        let r1: float? = none
        if page.ready {
            r1 = marquee(codes, measure_text(15.0, codes).width - box.width)
        }
        canvas_label(box.x - (r1 ?? 0.0), box.y, 15.0, 0x9bf1c9, codes)
        canvas_unclip()
    }
    label("codes", codes)
}
```

`painted()` takes a closure and gives it to the element made next, the label: when that element is drawn, the closure is run with it and draws on the canvas with AeVG, here the text clipped to the label's box and slid along by a marquee. The label is still there for layout and for a screen reader; only its drawing is the app's own. The view places it with `code_line(page)` inside a `size` block.

## Running it

From the root of this repository:

```sh
./port.sh characters
```

```sh
characters/build/characters
```

The first translates Moi's source, builds it and checks it; the second opens the window. To build it without the check, which is the slow part, `./port.sh --skipTests characters`: the port is then built and not held to Moi's. What `port.sh` needs is in [the ports' README](../README.md#running-it).

Type in the field, and press **Clear**, which cancels the timer and the count.

## How it is checked

`port.sh` runs Moi's own app, with no window, and the port through the same 20 steps, and compares what each has on screen after every one: each element's place, size, state and name. They must be the same to the letter. The steps are the `taps` of [`port.inc`](port.inc). What this does not cover is in [the ports' README](../CHECK.md).

## The picture

```sh
./shot.sh characters
```

[`shot.sh`](../shot.sh) runs the port with no window and asks aether-ui's test driver for a screenshot.
