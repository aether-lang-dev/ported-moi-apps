# Studio

A rehearsal planner that keeps nothing: a calendar to pick the day, two sliders for the hour and the minute, a list that opens to choose the room, and a second page with the rooms as tiles. A change of room says so at the foot of the page with a button to undo it; **Menu** slides a drawer in from the side, **Review plan** a sheet up from below, and **Reset plan** asks first. The same view is one column on a phone and two side by side in a wide window.

Ported to [Aether](https://github.com/aether-lang-dev/aether) from Mohammadreza Hajianpour's [Moi](https://github.com/aether-lang-dev/ported-moi-apps/tree/upstream), where it is [`examples/studio.moi`](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/studio.moi) in Chez Scheme.

![Studio, the Aether port](screenshot.png)

The port, as it opens. (The day is the one the check uses.)

| | |
|---|---|
| Moi's source | [`examples/studio.moi`](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/studio.moi) |
| Moi's own notes | [`docs/controls.md`](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/docs/controls.md), on `moi/controls` |
| The port | [`studio.ae`](studio.ae), written by [the translator](../tools/aether.ss) and not by hand |
| What the translator is told | [`port.inc`](port.inc): the source, the window's title, and the steps of the check |
| Checked | 89 steps, the same from both: see below |

## The view, as blocks

A view here is nested blocks that read as a description of the screen and are code that runs: the style aether-ui calls a [DSL with Scope](https://github.com/aether-lang-dev/aether-ui/blob/main/docs/guide/dsl-with-scope.md) ([more in the ports' README](../README.md#views-as-blocks)). This is the Schedule page, in [Moi](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/studio.moi) and in [`studio.ae`](studio.ae):

```scheme
(defview schedule [m width]
  (def day
    (controls/card 'calendar 8
      (controls/date-picker 'date "Rehearsal" m.day (event-fn :day) 1)))
  (def slot
    (controls/card 'slot 12
      (view/column 'form 8 'center
        (controls/time-picker 'clock "Start" m.start (event-fn :time))
        (view/size #f (if m.expanded? 160 52)
          (controls/dropdown 'room "Room" rooms m.room m.expanded?
            '(toggle) (event-fn :room)))
        (controls/tooltip "Check your room and time"
          (view/selected #t (view/button 'review "Review plan" '(panel details)))))))
  (let [height 420]
    (view/size #f (if (< width 640) (+ 12 (* 2 height)) height)
      (controls/split-view 'planner width 640 12 day slot))))
```

```aether
schedule(m: Plan, width: float) {
    size(fill(), fixed(if width < 640.0 { (12 + 2 * 420) as float } else { 420.0 })) {
        split_view("planner", width, 640.0, 12.0) {
            surface("calendar", "solid", 8.0) {
                date_picker("date", "Rehearsal", m.day, msg("day"), 1)
            }
            surface("slot", "solid", 12.0) {
                column("form", 8.0, "center") {
                    time_picker("clock", "Start", m.start, msg("time"))
                    size(fill(), fixed(if m.expanded { 160.0 } else { 52.0 })) {
                        dropdown("room", "Room", option_keys(app_rooms), option_labels(app_rooms), m.room, m.expanded, msg("toggle"), msg("room"))
                    }
                    tooltip("Check your room and time") {
                        selected(true) {
                            button("review", "Review plan", msg_s("panel", "details"))
                        }
                    }
                }
            }
        }
    }
}
```

Moi makes the two cards first, gives each a name, and hands both to `split-view`. An element is not a value here that could be made in one place and put in another: it is made where its call runs, in the block that is open. So `day` and `slot` are gone, and the two cards are written inside `split_view`'s block in the order they are wanted; the first is the left or the upper, by how wide the page is. One call can also stand for a great deal: `date_picker` adds a heading, two buttons, seven names of days and six rows of seven days, some sixty elements, to the card it is called in, and `time_picker` a label and two sliders. (Moi's `card` is a solid `surface` here.)

## Running it

From the root of this repository:

```sh
./port.sh studio
```

```sh
studio/build/studio
```

The first translates Moi's source, builds it and checks it; the second opens the window. To build it without the check, which is the slow part, `./port.sh --skipTests studio`: the port is then built and not held to Moi's. What `port.sh` needs is in [the ports' README](../README.md#running-it).

Pick a day, set the time, open **Room** and choose one, and **Undo** it. **Rooms**, at the foot, is the other page. **Menu** has the review and the reset. Make the window wider than 640 and the calendar and the times are side by side.

## How it is checked

`port.sh` runs Moi's own app, with no window, and the port through the same 89 steps, and compares what each has on screen after every one: each element's place, size, state and name, some ninety of them, with which take no input because a drawer, a sheet or a dialog is over them. They must be the same to the letter. Both are told the same day, since the calendar opens on today. The steps are the `taps` of [`port.inc`](port.inc):

- a day picked; the months each way, to a February, where the day is still one the month has; the hour and the minute by a press on each slider and by the keyboard; the page scrolled;
- the room's list opened and shut, scrolled, a room chosen, which says so with **Undo**; that pressed; the timer that takes the word away; the same room chosen again, which has nothing to undo; a tap that the word at the foot of the page takes for itself;
- the Rooms page and a tile there; the review sheet closed by **Done**, by a tap outside it and by Escape; the menu closed by its button and by a tap outside; **Reset plan** kept, and taken;
- Tab and Enter: a drawer opened from the keyboard has the keyboard in its first button, and a dialog in the one that asks for it;
- [`fixtures-wide/`](fixtures-wide/), 900 by 700: the calendar and the times side by side, the rooms four across; [`fixtures-small/`](fixtures-small/), 300 by 420.

What this does not cover is in [the ports' README](../CHECK.md). Not covered here:

- The hint, **Check your room and time**: Moi shows it by the button while the pointer is on it or the keyboard in it. The port shows it too, with aether-ui's drawn tooltip; the check does not look at it, since nothing is drawn there.
- Motion: the drawer and the sheet slide, the dialog and the word at the foot of the page fade in, in Moi. The port has each where it ends up, and the check compares that.
- The arrow keys anywhere but on a slider: Moi scrolls the page by them, the port does not scroll by the keyboard at all ([the ports' README](../CHECK.md)).
- The window made wider or narrower while it is open. The port lays the view out again, as Moi does, and nobody has looked; the check has each size as a run of its own.
- A phone's bars: the app keeps its controls clear of them and lets its panels run under them. Here the safe part of the window is all of it, on both sides.

## The picture

```sh
MOI_CLOCK=1710936000 ./shot.sh studio
```

[`shot.sh`](../shot.sh) runs the port with no window and asks aether-ui's test driver for a screenshot. `MOI_CLOCK` is the time the check tells both sides, 20 March 2024, so the picture does not change with the day it is made.
