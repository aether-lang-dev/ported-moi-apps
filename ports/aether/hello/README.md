# Hello

Moi's mascot: a robot to tap, which counts the taps and hops, and to drag about; a button that goes round the Night, Day and High contrast themes; the battery's charge; and a second tab, Motion, for the accelerometer. All of it but the buttons themselves is painted by the app. It is Moi's demo: its model is the library `demo/model`, and Moi's list of examples calls it Mascot.

Ported to [Aether](https://github.com/aether-lang-dev/aether) from Mohammadreza Hajianpour's [Moi](https://github.com/aether-lang-dev/ported-moi-apps/tree/main), where it is [`examples/hello.moi`](https://github.com/aether-lang-dev/ported-moi-apps/blob/main/examples/hello.moi) in Chez Scheme, with the model of [`examples/demo/model.moi`](https://github.com/aether-lang-dev/ported-moi-apps/blob/main/examples/demo/model.moi).

![Hello, the Aether port](screenshot.png)

The port, after two taps.

| | |
|---|---|
| Moi's source | [`examples/hello.moi`](https://github.com/aether-lang-dev/ported-moi-apps/blob/main/examples/hello.moi), with [`examples/demo/model.moi`](https://github.com/aether-lang-dev/ported-moi-apps/blob/main/examples/demo/model.moi) |
| Moi's own notes | [`docs/themes.md`](https://github.com/aether-lang-dev/ported-moi-apps/blob/main/docs/themes.md), where it shows the three themes |
| The port | [`hello.ae`](hello.ae), written by [the translator](../../../tools/aether.ss) and not by hand |
| What the translator is told | [`port.inc`](port.inc): the source, the window's title, and the steps of the check |
| Checked | 44 steps, the same from both: see below |

## Running it

From the root of this repository:

```sh
ports/aether/port.sh hello
```

```sh
ports/aether/hello/build/hello
```

The first translates Moi's source, builds it and checks it; the second opens the window. What `port.sh` needs is in [the ports' README](../README.md#running-it). The robot is Moi's own picture, `assets/moi.png` of its checkout, so the port is run with that checkout there.

Tap the robot, or drag it. Press the button above it to change the theme, and **Motion** for the other tab.

## How it is checked

`port.sh` runs Moi's own app, with no window, and the port through the same 44 steps, and compares what each has on screen after every one: each element's place, size, state and name. They must be the same to the letter. So must what the app paints itself, which here is nearly everything: each box, picture, shape and label, where it is and in what colour, in each of the three themes, with the robot at rest, lifted by a tap and dragged aside and held, and with the keyboard on each control in turn. And what the app writes in the host's log, a line for each tap and each change of tab. The steps are the `taps` of [`port.inc`](port.inc). What this does not cover is in [the ports' README](../README.md).

Not covered here, because a desktop has none or Moi's headless host gives none, on either side: a battery's charge, so the header says there is none; an accelerometer's readings, so Motion says **No accelerometer** and its three bars are never drawn; the app being taken up again, Moi's `resume`; and the tap felt in the hand. In a window on macOS the port asks `pmset` for the charge; nothing checks that. The robot's hop and the highlight's slide are motion, which the port does not have unless `MOI_MOTION` is set ([the ports' README](../README.md)).

## The picture

```sh
ports/aether/shot.sh hello 180,300 180,300
```

[`shot.sh`](../shot.sh) runs the port with no window and asks aether-ui's test driver for a screenshot.
