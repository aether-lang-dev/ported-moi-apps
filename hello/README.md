# Hello

Moi's mascot: a robot to tap, which counts the taps and hops, and to drag about; a button that goes round the Night, Day and High contrast themes; the battery's charge; and a second tab, Motion, for the accelerometer. All of it but the buttons themselves is painted by the app. It is Moi's demo: its model is the library `demo/model`, and Moi's list of examples calls it Mascot.

Ported to [Aether](https://github.com/aether-lang-dev/aether) from Mohammadreza Hajianpour's [Moi](https://github.com/aether-lang-dev/ported-moi-apps/tree/upstream), where it is [`examples/hello.moi`](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/hello.moi) in Chez Scheme, with the model of [`examples/demo/model.moi`](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/demo/model.moi).

![Hello, the Aether port](screenshot.png)

The port, after two taps.

| | |
|---|---|
| Moi's source | [`examples/hello.moi`](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/hello.moi), with [`examples/demo/model.moi`](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/demo/model.moi) |
| Moi's own notes | [`docs/themes.md`](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/docs/themes.md), where it shows the three themes |
| The port | [`hello.ae`](hello.ae), written by [the translator](../tools/aether.ss) and not by hand |
| What the translator is told | [`port.inc`](port.inc): the source, the window's title, and the steps of the check |
| Checked | 44 steps, the same from both: see below |

## The view, as blocks

A view here is nested blocks that read as a description of the screen and are code that runs: the style aether-ui calls a [DSL with Scope](https://github.com/aether-lang-dev/aether-ui/blob/main/docs/guide/dsl-with-scope.md) ([more in the ports' README](../README.md#views-as-blocks)). This is one of the two tabs, in [Moi](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/hello.moi) and in [`hello.ae`](hello.ae):

```scheme
(defview tab [key title active?]
  (view/paint
    (fn [tree node]
      (let* [b (view/node-bounds node) theme (view/node-theme node)
          frost (theme/color theme 'text)]
        (when (or (eq? node (view/pressed tree)) (eq? node (view/hovered tree)))
          (canvas/opacity (if (eq? node (view/pressed tree)) .16 .07)
            (fn [] (canvas/rounded-rect (layout/inset b 5) 19 frost))))
        (when (eq? node (view/focused tree))
          (canvas/rounded-rect (layout/bounds (- (cx b) 16) (+ (cy b) 17) 32 3) 1.5
            (theme/color theme (if active? 'on-accent 'focus))))))
    (view/size #f #f (view/selected active? (view/button key title (list key))))))
```

```aether
tab(key: string, title: string, active: bool) {
    painted() callback |node: int| {
        b = node_bounds(node)
        theme = node_theme(node)
        if node == pressed_element() || node == hovered_element() {
            canvas_opacity(if node == pressed_element() { 0.16 } else { 0.07 })
            canvas_rounded_rect(inset_box(b, 5.0), 19.0, theme_tone(theme, "text"))
            canvas_restore()
        }
        if node == focused_element() {
            canvas_rounded_rect(bounds(cx(b) - 16.0, cy(b) + 17.0, 32.0, 3.0), 1.5, theme_tone(theme, if active { "on-accent" } else { "focus" }))
        }
    }
    size(fill(), fill()) {
        selected(active) {
            button(key, title, msg(key))
        }
    }
}
```

A painter and the element it paints are written together. The closure given to `painted()` is run each time the tab is drawn, and asks then whether this is the element being pressed, hovered or focused, and what the theme around it is, so one function serves both tabs in all three themes. The navigation bar is two calls of it in a row: `tab("hello", "Hello", !is_motion)` and `tab("motion", "Motion", is_motion)`.

## Running it

From the root of this repository:

```sh
./port.sh hello
```

```sh
hello/build/hello
```

The first translates Moi's source, builds it and checks it; the second opens the window. To build it without the check, which is the slow part, `./port.sh --skipTests hello`: the port is then built and not held to Moi's. What `port.sh` needs is in [the ports' README](../README.md#running-it). The robot is Moi's own picture, `assets/moi.png` of its checkout, so the port is run with that checkout there.

Tap the robot, or drag it. Press the button above it to change the theme, and **Motion** for the other tab.

## How it is checked

`port.sh` runs Moi's own app, with no window, and the port through the same 44 steps, and compares what each has on screen after every one: each element's place, size, state and name. They must be the same to the letter. So must what the app paints itself, which here is nearly everything: each box, picture, shape and label, where it is and in what colour, in each of the three themes, with the robot at rest, lifted by a tap and dragged aside and held, and with the keyboard on each control in turn. And what the app writes in the host's log, a line for each tap and each change of tab. The steps are the `taps` of [`port.inc`](port.inc). What this does not cover is in [the ports' README](../CHECK.md).

Not covered here, because a desktop has none or Moi's headless host gives none, on either side: a battery's charge, so the header says there is none; an accelerometer's readings, so Motion says **No accelerometer** and its three bars are never drawn; the app being taken up again, Moi's `resume`; and the tap felt in the hand. In a window the port asks aether-ui for the charge (`battery_level`) and for the tap (`haptic`); nothing checks either. The robot's hop and the highlight's slide are motion, which the port does not have unless `MOI_MOTION` is set ([the ports' README](../CHECK.md)).

## The picture

```sh
./shot.sh hello 180,300 180,300
```

[`shot.sh`](../shot.sh) runs the port with no window and asks aether-ui's test driver for a screenshot.
