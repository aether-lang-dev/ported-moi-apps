# List

A lazy list of 10,000 rows. Only the rows in view are built, and the heading names the row that was picked.

Ported to [Aether](https://github.com/aether-lang-dev/aether) from Mohammadreza Hajianpour's [Moi](https://github.com/aether-lang-dev/ported-moi-apps/tree/upstream), where it is [`examples/list.moi`](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/list.moi) in Chez Scheme.

![List, the Aether port](screenshot.png)

The port, with row 3 picked.

| | |
|---|---|
| Moi's source | [`examples/list.moi`](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/list.moi) |
| The port | [`list.ae`](list.ae), written by [the translator](../tools/aether.ss) and not by hand |
| What the translator is told | [`port.inc`](port.inc): the source, the window's title, and the steps of the check |
| Checked | 4 steps, the same from both: see below |

## The view, as blocks

A view here is nested blocks that read as a description of the screen and are code that runs: the style aether-ui calls a [DSL with Scope](https://github.com/aether-lang-dev/aether-ui/blob/main/docs/guide/dsl-with-scope.md) ([more in the ports' README](../README.md#views-as-blocks)). This is the whole view, in [Moi](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/list.moi) and in [`list.ae`](list.ae):

```scheme
(defview view [selection]
  (ui/column (options (gap 8))
    (ui/text (if selection (format "Selected ~d" selection) "Choose a row") (live-region #t))
    (ui/lazy-column items (key :list) (item-key values)
      (render (fn [item]
          (ui/inset
            (ui/button (format "Row ~d" item)
              (selected (eqv? item selection)) (on-click (list 'pick item)))
            (padding 4))))
      (row-height 56) (scroll-indicators :auto) (content-padding 0 0 0 12))
    (ui/text "10,000 rows")))
```

```aether
view(selection: int?) {
    column("view/view", 8.0, "center") {
        live_region(true) {
            label("text#0", if selection != none { "Selected ${selection!}" } else { "Choose a row" })
        }
        content_padding(0.0, 0.0, 0.0, 12.0) {
            scroll_indicators("auto") {
                lazy_column("list", app_items.len, 56.0) callback |r1: int| {
                    item = app_items[r1]
                    keyed("${item}") {
                        inset("inset", 4.0) {
                            selected(selection == item) {
                                button("button", "Row ${item}", msg_n("pick", item))
                            }
                        }
                    }
                }
            }
        }
        label("text#1", "10,000 rows")
    }
}
```

Most blocks here run at once. The one after `lazy_column` is a closure with a parameter, kept and run later: once for each row that is in view, with that row's number, and again as the list is scrolled. Inside it the same words build the row, so a row of a lazy list is written exactly as any other part of a view.

## Running it

From the root of this repository:

```sh
./port.sh list
```

```sh
list/build/list
```

The first translates Moi's source, builds it and checks it; the second opens the window. To build it without the check, which is the slow part, `./port.sh --skipTests list`: the port is then built and not held to Moi's. What `port.sh` needs is in [the ports' README](../README.md#running-it).

Scroll, and pick a row.

## How it is checked

`port.sh` runs Moi's own app, with no window, and the port through the same 4 steps, and compares what each has on screen after every one: each element's place, size, state and name. They must be the same to the letter. The steps are the `taps` of [`port.inc`](port.inc). What this does not cover is in [the ports' README](../CHECK.md).

## The picture

```sh
./shot.sh list 180,237
```

[`shot.sh`](../shot.sh) runs the port with no window and asks aether-ui's test driver for a screenshot.
