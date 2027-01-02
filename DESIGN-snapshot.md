# A readable snapshot of what is on screen

**A proposal, 1 January 2027, and what it says was missing is as it was then.
Steps 1 to 4 are built**, the fourth still to be tried with VoiceOver on: aether-ui has
`canvas_semantics`, and the ports use it ([how that is checked](CHECK.md#what-is-said-of-what-is-drawn)).
Of step 5, the other systems, aether-ui has Linux (GTK4), where no port has been
tried; Windows, iOS and Android are not built. It is for aether-ui
(at `f4e71482`), with these ports as its first user. The session that works on
aether-ui has read it, and its changes to the list and to who keeps it are in.

## The problem

Everything a port shows is drawn on one canvas. Nothing outside the app can
tell what is on it. Asked through aether-ui's test driver, with no window,
Tasks and Sona each answer the same way:

| Asked | Answer |
|---|---|
| `GET /widgets` | a stack and a canvas, with no text, and the driver's own banner |
| `GET /widget/{id}/a11y` of the canvas | role `""`, name `""` |
| `GET /canvas/1/nodes` | the shapes painted: rectangles, and paths with their text and colours |

So the words "1 of 3 complete" can be found as a painted path, but not that
"Walk" is a checkbox, that it is ticked, or that it can be pressed. A screen
reader would be told of an empty canvas. That last is from what the driver
reports and from reading the backends; VoiceOver itself was not tried.

This is not only the ports' problem. aether-ui's own notes say the same of
every canvas, vg scene and `chromed` button face
([toolkit-envy](https://github.com/aether-lang-dev/aether-ui/blob/main/docs/design/toolkit-envy.md),
F2.7), and that it should be settled before drawn controls are on by default.

## The proposal in short

**One list of what is on screen, made once, used three times:** by the
screen reader, by tests, and by an inspector. If the three read the same
list, a test that finds the Save button by its name shows that a screen
reader can find it too.

aether-ui already has the outline of this (toolkit-envy G1, for the list;
S1, for finding things by role and name). This proposal adds what Moi has
worked out in use: what goes in the list, what stays out, and what must be
checked when an action comes back.

## What Moi has

- **One tree.** Layout, painting, hit testing, tests, the inspector and the
  system's accessibility bridges all read it.
- **A rule for what a screen reader is told.** Controls, labels, progress,
  named groups and scrolling areas are; anything hidden, scrolled out of
  view, behind a dialog, or marked decorative is not. Each item's parent is
  the nearest group or scrolling area, so stacks used only for layout do not
  show.
- **Bounds twice:** the whole rectangle, and the part that can be seen.
- **Actions that are checked again.** Before one is carried out, the
  interface thread makes sure the element is still there, visible and
  enabled.
- **Passwords masked** in the tree itself, so no reader of it can leak one.
- **An inspector,** `moi inspect`: the tree as text, as JSON or as a page,
  with the source line that made each element. Ordinary builds leave it out.

Its bridges are fullest on Windows and Android. Those for macOS and Linux it
calls experimental, so they are not a model to follow.

## What aether-ui has already

| Part | State |
|---|---|
| Role, name and description for a real widget; announcements; grids | Done on all five backends |
| A driver any program can ask over HTTP, left out of ordinary builds | Done |
| A way for vg to publish a list per canvas to that driver | Done, for painted shapes (`/canvas/{id}/nodes`) |
| An inspector app, which is a client of the driver | Done, for real widgets |
| What a canvas's shapes *mean* | Missing |
| A canvas's contents given to the system's accessibility | Missing on every backend |
| Finding by role and name; acting through accessibility | Missing |

## The list

Flat, in reading order, one entry for each thing a person would name:

```json
{"canvas": 1, "frame": 57,
 "entries": [
   {"id": "tasks/walk", "parent": "", "role": "group", "name": "Walk",
    "bounds": [16, 123, 328, 84], "visible": [16, 123, 328, 84]},
   {"id": "tasks/walk/checkbox", "parent": "tasks/walk",
    "role": "checkbox", "name": "Walk", "states": {"checked": true},
    "bounds": [48, 155, 20, 20], "visible": [48, 155, 20, 20],
    "actions": ["press"]}],
 "errors": []}
```

`frame` goes up when the list changes, so a test can wait for that. `errors`
has the ids used twice and the controls with no name.

| Field | Rule |
|---|---|
| `id` | From the element's own key and those above it, never from its position. Two the same is an error that is reported, not an entry dropped |
| `parent` | The nearest container in the list: a group, scrolling area, list, tab list, dialog or grid. It has an entry itself |
| `role` | aether-ui's present words (`textbox` and `progressbar` among them), and `switch`, `text` and `scroll`, which they lack |
| `name`, `description` | What is read out |
| `value` | In words, as read out: "40 %", or a field's text. A password's is empty, and its state is `protected` |
| `min`, `max`, `now`, `step` | Numbers, for a slider or progress |
| `states` | Those that apply, each with what it is: `focused`, `disabled`, `selected`, `checked` (true, false or `"mixed"`), `expanded`, `invalid`, `protected`. So "not ticked" differs from "can not be ticked" |
| `index`, `count` | In a long list of which only some rows exist: "3 of 200" |
| `bounds`, `visible` | From the canvas's top left, before any scaling of it. `visible` is cut to what can be seen |
| `actions` | Those it takes of `press`, `increase`, `decrease`, `set_value`, `scroll`, `focus`, `expand`, `collapse`, `show` |

**What is scrolled out of view** is listed if it exists, with an empty
`visible`. It can not be pressed, and takes `show`, which scrolls to it. Moi
leaves such things out, so the ports' check compares only what can be seen.
What is hidden, behind a dialog or decorative is not listed.

Colours, fonts and painted shapes stay out: `/canvas/{id}/nodes` has them.
So do source lines, in the first version: Aether would have to record where
each call was made, and nobody has asked for it yet.

## Who does what

1. **Whoever draws says what it means.** For the ports that is `moi_ui.ae`,
   which holds all of it already: the check's dump writes each element's key,
   role, name, place and state. For drawn controls it is aether-ui's `ui`.
2. **aether-ui's `ui` keeps the list, in Aether,** in a small module of its
   own, for each canvas, and works out what changed since the last frame. Not
   vg: plain canvas drawings need it too, `ui` has the roles already, and vg
   is also used by programs that are not aether-ui's.
3. **Each backend only translates:** it gives the entries to the system as
   the canvas's children, and hands back any action, by `id`.
4. **The app decides.** An action goes the way a click or a key does, and is
   refused if the element has gone, or is hidden or disabled. The app gives
   one function for each canvas, called on the interface thread.

The list is made only while something is reading it, a screen reader or the
driver, so an app that nobody is reading pays nothing. For the driver that is
known to work, as `/nodes` does it now. Whether all five systems can say that
a screen reader is there is to be found out in step 4.

## Privacy

The list is whatever is on the user's screen, so:

- it reaches other programs only through the system's accessibility, as any
  app's does, or through the driver, which ordinary builds do not have;
- it is never written to a file or a log unless someone asks;
- passwords are left out where the list is made, not where it is read.

## Steps

Each is useful if the next is never done.

| | Step | Where | Done when | Size |
|---|---|---|---|---|
| 1 | The list, and `GET /canvas/{id}/semantics` | `ui` and the driver; `moi_ui.ae` fills it | Tasks' checkboxes are there by name, and every port's list agrees with Moi's own in the check | Small |
| 2 | Find and act: `GET /find?role=&name=`, over real widgets and canvases together, and an action by `id` | the driver | a port is driven with no coordinates | Small |
| 3 | The inspector shows a canvas's contents | `apps/inspector` | it browses Sona, and marks controls with no name | Small |
| 4 | The system's accessibility, on macOS first | the AppKit backend | VoiceOver reads and works Tasks, tried by a person | Medium |
| 5 | The same on Windows, GTK, iOS and Android | one backend at a time | its own screen reader does | Large |

Step 1 can be held to something outside itself: the ports' check already runs
Moi's app beside each port, and Moi can be asked for its own list.

## Not proposed

- **Text editing through accessibility.** Reading and replacing a field's
  text by ranges is the hard part, and aether-ui's real text fields have it
  from the system. A drawn field gets a name and a value.
- **Moi's signal graph, history and live code reload.** They are about Moi's
  way of running a program, and not about what is on screen.
- **A second server or protocol.** The driver is enough.

## To decide

1. **Hand-written bridges, or AccessKit?** AccessKit is a library that does
   steps 4 and 5 for several systems, but it is Rust, in a C build.
   *Recommended: hand-written for macOS, then decide with that cost known.*
   aether-ui already talks to each system's accessibility by hand.
2. **Shall steps 1 to 3 go ahead?** The aether-ui session will do them if Paul
   says so, and would settle the shape of the call first; the `moi_ui.ae`
   side is then done here. They need the driver's code only. Step 4 changes
   what every backend must provide, and is a separate decision.
3. **Is step 4 wanted for the ports, or only for aether-ui's own drawn
   controls?** The work is the same. *Recommended: try it on Tasks, the
   smaller thing, first.*
