# Palette

A hue turned in steps of 15 degrees, five shades of it as swatches, the one picked shown as `#RRGGBB`, and a button that copies that to the clipboard.

Ported to [Aether](https://github.com/aether-lang-dev/aether) from Mohammadreza Hajianpour's [Moi](https://github.com/aether-lang-dev/ported-moi-apps/tree/main), where it is [`examples/palette/main.moi`](https://github.com/aether-lang-dev/ported-moi-apps/blob/main/examples/palette/main.moi) in Chez Scheme.

![Palette, the Aether port](screenshot.png)

The port, as it opens.

| | |
|---|---|
| Moi's source | [`examples/palette/main.moi`](https://github.com/aether-lang-dev/ported-moi-apps/blob/main/examples/palette/main.moi), with [`palette/model.moi`](https://github.com/aether-lang-dev/ported-moi-apps/blob/main/examples/palette/palette/model.moi) |
| Moi's own notes | [`examples/palette/README.md`](https://github.com/aether-lang-dev/ported-moi-apps/blob/main/examples/palette/README.md) |
| The port | [`palette.ae`](palette.ae), written by [the translator](../../../tools/aether.ss) and not by hand |
| What the translator is told | [`port.inc`](port.inc): the source, the window's title, and the steps of the check |
| Packages | Moi's `moi-swatches`, and the `moi-spectrum` it brings, are "All rights reserved" and not MIT. Nothing of them is copied or translated, and their source was not read. What Palette uses of them is written afresh in [`moi_swatches/`](moi_swatches/), from what Moi's own Palette shows when it runs: see below. |
| Checked | 48 steps, the same from both: see below |

## Running it

From the root of this repository:

```sh
ports/aether/port.sh palette
```

```sh
ports/aether/palette/build/palette
```

The first translates Moi's source, builds it and checks it; the second opens the window. What `port.sh` needs is in [the ports' README](../README.md#running-it). Moi's `./moi deps` fetches the two packages for Moi's side of the check, as it does for any Moi project that pins them.

Press **+15°** or **−15°** to turn the hue, pick a swatch, then **Copy hex**.

## How it is checked

`port.sh` runs Moi's own app, with no window, and the port through the same 48 steps, and compares what each has on screen after every one: each element's place, size, state and name. They must be the same to the letter. A swatch's name is its colour, so every colour of every hue is compared. So is what is on the clipboard, which with no window is kept by each side and is not the system's. The steps are the `taps` of [`port.inc`](port.inc). What this does not cover is in [the ports' README](../README.md).

The package's colours are the textbook's HSV to RGB, with a saturation and a value for each of the five shades (0.15 and 0.99, 0.38 and 0.97, 0.62 and 0.91, 0.76 and 0.70, 0.84 and 0.42), each part rounded to the nearest of 256, a half going up. Those ten numbers were fitted to what Moi's Palette shows, and give every one of the 120 colours it can show, five for each of its 24 hues, with none left over. The app has no other hue, so nothing is known of what theirs gives between two steps.

A swatch is drawn as a picture of the first frame of Moi's Palette shows it: the colour to the edges with rounded corners, and round the one picked a white edge and a dark one inside it. The corners' radius and those two colours are read off that picture, and are near, not exact.

Not covered here: how a swatch is drawn, since theirs draws by Moi's canvas itself, where the check can not see, nor what it does under the pointer or with the keyboard on it, which has not been seen and the port's does not do; and **Clipboard unavailable**, which Moi's headless host never says, and the port never does, aether-ui's clipboard having no word for a failure ([GAPS.md](../GAPS.md)).

## The picture

```sh
ports/aether/shot.sh palette
```

[`shot.sh`](../shot.sh) runs the port with no window and asks aether-ui's test driver for a screenshot.
