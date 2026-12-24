# Daybreak

A daily planner, and the largest of Moi's examples: tasks with dates, times and priorities, a calendar, sheets to edit and to organize, a sky that the app paints itself and that changes with the theme, a sound when a task is completed, and a file the tasks are kept in.

Ported to [Aether](https://github.com/aether-lang-dev/aether) from Mohammadreza Hajianpour's [Moi](https://github.com/aether-lang-dev/ported-moi-apps/tree/upstream), where it is [`examples/daybreak/main.moi`](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/daybreak/main.moi) in Chez Scheme.

![Daybreak, the Aether port](screenshot.png)

The port, with the tasks of [`fixtures-shot/`](fixtures-shot/).

| | |
|---|---|
| Moi's source | [`examples/daybreak/main.moi`](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/daybreak/main.moi) |
| Moi's own notes | [`examples/daybreak/README.md`](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/daybreak/README.md) |
| The port | [`daybreak.ae`](daybreak.ae), written by [the translator](../tools/aether.ss) and not by hand |
| What the translator is told | [`port.inc`](port.inc): the source, the window's title, and the steps of the check |
| Packages | Moi's `moi-forms` and `moi-sound`, ported to Aether in [`moi_forms/`](moi_forms/) and [`moi_sound/`](moi_sound/). |
| Checked | 117 steps, the same from both: see below |

## The view, as blocks

A view here is nested blocks that read as a description of the screen and are code that runs: the style aether-ui calls a [DSL with Scope](https://github.com/aether-lang-dev/aether-ui/blob/main/docs/guide/dsl-with-scope.md) ([more in the ports' README](../README.md#views-as-blocks)). This is a task's star, in [Moi](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/daybreak/day/agenda.moi) and in [`daybreak.ae`](daybreak.ae):

```scheme
(defview favorite [t]
  (view/animate 'star (if t.starred? 1 0) pop
    (view/selected t.starred?
      (tap 'star (string-append (if t.starred? "Unstar " "Star ") t.title)
        (list 'star t.id)
        (fn [tree node w h n]
          (dot (- w 32) (half h) 16 (feedback tree node (paper n) (sun n)))
          (star (- w 32) (half h) 9.65 (view/animated node 'star) n))))))
```

```aether
favorite(t: Task) {
    animate("star", if t.starred { 1.0 } else { 0.0 }, app_pop!) {
        selected(t.starred) {
            event = msg_n("star", t.id)
            painted() callback |node: int| {
                box = node_bounds(node)
                canvas_translate(box.x, box.y)
                w = box.width
                h = box.height
                n = root_animation("night")
                dot(w - 32.0, half(h), 16.0, feedback(node, paper(n), sun(n)))
                star(w - 32.0, half(h), 9.65, animated(node, "star"), n)
                canvas_restore()
            }
            button("star", "${if t.starred { "Unstar " } else { "Star " }}${t.title}", event)
        }
    }
}
```

Three things are layered on one button by nesting. `animate` gives what is inside it a value named `star` that moves towards 1 or 0 as the star is set or cleared; `selected` marks it as chosen; `painted()` hands the button a closure that draws it, and the closure reads that moving value back with `animated(node, "star")` to size the star. Nearly everything in Daybreak is drawn this way, by the app, on AeVG.

## Running it

From the root of this repository:

```sh
./port.sh daybreak
```

```sh
daybreak/build/daybreak
```

The first translates Moi's source, builds it and checks it; the second opens the window. To build it without the check, which is the slow part, `./port.sh --skipTests daybreak`: the port is then built and not held to Moi's. What `port.sh` needs is in [the ports' README](../README.md#running-it).

Tap the date for the calendar, the sun for night, the sliders to sort and filter, and **Add task**.

## Where it keeps its tasks

Where Moi's does: the user's own preferences directory, `~/Library/Application Support/moi/Daybreak/` on macOS, unless `DAYBREAK_DATA` names a directory that is there already. The first launch adds five examples to the day.

It finds its pictures, fonts and sound in `examples/daybreak/assets` of the Moi checkout, which is `upstream/` at the root of this repository unless `MOI_ROOT` named another when it was built.

The check also opens three kept files: a good one ([`fixtures-kept/`](fixtures-kept/)), a damaged one ([`fixtures-damaged/`](fixtures-damaged/)) and none ([`fixtures-lost/`](fixtures-lost/)).

## How it is checked

`port.sh` runs Moi's own app, with no window, and the port through the same 117 steps, and compares what each has on screen after every one: each element's place, size, state and name. They must be the same to the letter. So must the files each writes, byte for byte. The steps are the `taps` of [`port.inc`](port.inc). What this does not cover is in [the ports' README](../CHECK.md).

## The picture

```sh
cp -R daybreak/fixtures-shot /tmp/daybreak-shot
DAYBREAK_DATA=/tmp/daybreak-shot MOI_CLOCK=1798027200 ./shot.sh daybreak wait wait wait
```

[`shot.sh`](../shot.sh) runs the port with no window and asks aether-ui's test driver for a screenshot. `MOI_CLOCK` is the day those tasks are for.
