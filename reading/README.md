# Reading

A reading log: a light and a dark theme, a switch that keeps the screen awake, radios for pages or minutes, a slider, a progress bar and a button. Every control works from the keyboard.

Ported to [Aether](https://github.com/aether-lang-dev/aether) from Mohammadreza Hajianpour's [Moi](https://github.com/aether-lang-dev/ported-moi-apps/tree/upstream), where it is [`examples/reading.moi`](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/reading.moi) in Chez Scheme.

![Reading, the Aether port](screenshot.png)

The port, as it opens.

| | |
|---|---|
| Moi's source | [`examples/reading.moi`](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/reading.moi) |
| The port | [`reading.ae`](reading.ae), written by [the translator](../tools/aether.ss) and not by hand |
| What the translator is told | [`port.inc`](port.inc): the source, the window's title, and the steps of the check |
| Checked | 19 steps, the same from both: see below |

## The view, as blocks

A view here is nested blocks that read as a description of the screen and are code that runs: the style aether-ui calls a [DSL with Scope](https://github.com/aether-lang-dev/aether-ui/blob/main/docs/guide/dsl-with-scope.md) ([more in the ports' README](../README.md#views-as-blocks)). This is the page, without the sizes worked out above it, in [Moi](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/reading.moi) and in [`reading.ae`](reading.ae):

```scheme
(view/themed (if night? theme/night theme/day)
  (view/stack 'page 'start 'start
    (view/at (layout/x safe) top (layout/width safe) height
      (view/content-padding 18 18 18 (+ 18 bottom)
        (view/scroll-view 'scroll 'vertical
          (view/column 'main 12 'center
            (view/type-style 'display (view/label 'title "Reading log"))
            (view/switch 'theme "Dark theme" night? '(theme))
            (view/switch 'awake "Keep screen awake" @awake? '(awake))
            (view/row 'units 6 'center
              (view/radio 'pages "Pages" p? '(unit pages) 'units)
              (view/radio 'minutes "Minutes" (not p?) '(unit minutes) 'units))
            (reader mode)))))))
```

```aether
themed(if night { "night" } else { "day" }) {
    stack("page", "start", "start") {
        at(safe.x, top, fixed(safe.width), fixed(height)) {
            content_padding(18.0, 18.0, 18.0, 18.0 + fmax(0.0, height - safe.height)) {
                scroll_view("scroll") {
                    column("main", 12.0, "center") {
                        type_style("display") {
                            label("title", "Reading log")
                        }
                        switch_button("theme", "Dark theme", night, msg("theme"))
                        switch_button("awake", "Keep screen awake", app_awake, msg("awake"))
                        row("units", 6.0, "center") {
                            radio("pages", "Pages", p, msg_s("unit", "pages"), "units")
                            radio("minutes", "Minutes", !p, msg_s("unit", "minutes"), "units")
                        }
                        reader(mode)
                    }
                }
            }
        }
    }
}
```

A block can set something for everything inside it, however deep: `themed("night") { ... }` is the whole of the dark theme, and every control in it reads its colours from there. `reader(mode)`, the slider, the progress bar and the button, is a function in another part of the file that adds to the column it is called in. (`switch` is a word of Aether's, so Moi's is `switch_button` here.)

## Running it

From the root of this repository:

```sh
./port.sh reading
```

```sh
reading/build/reading
```

The first translates Moi's source, builds it and checks it; the second opens the window. To build it without the check, which is the slow part, `./port.sh --skipTests reading`: the port is then built and not held to Moi's. What `port.sh` needs is in [the ports' README](../README.md#running-it).

Turn on **Dark theme**, drag the slider, and move about with Tab and the arrow keys.

## How it is checked

`port.sh` runs Moi's own app, with no window, and the port through the same 19 steps, and compares what each has on screen after every one: each element's place, size, state and name. They must be the same to the letter. The steps are the `taps` of [`port.inc`](port.inc). What this does not cover is in [the ports' README](../CHECK.md).

## The picture

```sh
./shot.sh reading
```

[`shot.sh`](../shot.sh) runs the port with no window and asks aether-ui's test driver for a screenshot.
