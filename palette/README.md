# Palette

A hue turned in steps of 15 degrees, five shades of it as swatches, the one picked shown as `#RRGGBB`, and a button that copies that to the clipboard.

Ported to [Aether](https://github.com/aether-lang-dev/aether) from Mohammadreza Hajianpour's [Moi](https://github.com/aether-lang-dev/ported-moi-apps/tree/upstream), where it is [`examples/palette/main.moi`](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/palette/main.moi) in Chez Scheme.

![Palette, the Aether port](screenshot.png)

The port, as it opens.

| | |
|---|---|
| Moi's source | [`examples/palette/main.moi`](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/palette/main.moi), with [`palette/model.moi`](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/palette/palette/model.moi) |
| Moi's own notes | [`examples/palette/README.md`](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/palette/README.md) |
| The port | [`palette.ae`](palette.ae), written by [the translator](../tools/aether.ss) and not by hand |
| What the translator is told | [`port.inc`](port.inc): the source, the window's title, and the steps of the check |
| Packages | Moi's `moi-swatches`, and the `moi-spectrum` it brings, are "All rights reserved" and not MIT. Nothing of them is copied or translated, and their source was not read. What Palette uses of them is written afresh in [`moi_swatches/`](moi_swatches/), from what Moi's own Palette shows when it runs: see below. |
| Checked | 48 steps, the same from both: see below |

## The view, as blocks

A view here is nested blocks that read as a description of the screen and are code that runs: the style aether-ui calls a [DSL with Scope](https://github.com/aether-lang-dev/aether-ui/blob/main/docs/guide/dsl-with-scope.md) ([more in the ports' README](../README.md#views-as-blocks)). This is the ramp and the hue buttons, in [Moi](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/palette/main.moi) and in [`palette.ae`](palette.ae):

```scheme
(apply view/row 'ramp 6 'center
  (map (fn [rgb i]
      (swatch-button (format "shade-~a" i) rgb (= m.shade i) (list 'pick i)))
    (ramp hue) '(0 1 2 3 4)))
(view/row 'hue 10 'center
  (view/button 'prev "−15°" '(rotate -15))
  (view/size 84 #f (view/label 'degrees (format "Hue ~a°" hue)))
  (view/button 'next "+15°" '(rotate 15)))
```

```aether
row("ramp", 6.0, "center") {
    r1 = moi_swatches.ramp(hue)
    r2 = [0, 1, 2, 3, 4]
    for r3 in 0..r1.len {
        rgb = r1[r3]
        i = r2[r3]
        moi_swatches.swatch_button("shade-${i}", rgb, m.shade == i, msg_n("pick", i))
    }
}
row("hue", 10.0, "center") {
    button("prev", "−15°", msg_n("rotate", -15))
    size(fixed(84.0), fill()) {
        label("degrees", "Hue ${hue}°")
    }
    button("next", "+15°", msg_n("rotate", 15))
}
```

Moi builds a list of buttons with `map` and hands it to the row with `apply`. Here the row's block has a `for` in it, and each turn of the loop adds a button to the row. `swatch_button` is not a word of the runtime's: it comes from another module, [`moi_swatches`](../packages/moi_swatches/module.ae), and adds to the block it is called in all the same, so a package can bring elements of its own.

## Running it

From the root of this repository:

```sh
./port.sh palette
```

```sh
palette/build/palette
```

The first translates Moi's source, builds it and checks it; the second opens the window. To build it without the check, which is the slow part, `./port.sh --skipTests palette`: the port is then built and not held to Moi's. What `port.sh` needs is in [the ports' README](../README.md#running-it). Moi's `./moi deps` fetches the two packages for Moi's side of the check, as it does for any Moi project that pins them.

Press **+15°** or **−15°** to turn the hue, pick a swatch, then **Copy hex**.

## How it is checked

`port.sh` runs Moi's own app, with no window, and the port through the same 48 steps, and compares what each has on screen after every one: each element's place, size, state and name. They must be the same to the letter. A swatch's name is its colour, so every colour of every hue is compared. So is what is on the clipboard, which with no window is kept by each side and is not the system's. The steps are the `taps` of [`port.inc`](port.inc). What this does not cover is in [the ports' README](../CHECK.md).

The package's colours are the textbook's HSV to RGB, with a saturation and a value for each of the five shades (0.15 and 0.99, 0.38 and 0.97, 0.62 and 0.91, 0.76 and 0.70, 0.84 and 0.42), each part rounded to the nearest of 256, a half going up. Those ten numbers were fitted to what Moi's Palette shows, and give every one of the 120 colours it can show, five for each of its 24 hues, with none left over. The app has no other hue, so nothing is known of what theirs gives between two steps.

A swatch is drawn as a picture of the first frame of Moi's Palette shows it: the colour to the edges with rounded corners, and round the one picked a white edge and a dark one inside it. The corners' radius and those two colours are read off that picture, and are near, not exact.

Not covered here: how a swatch is drawn, since theirs draws by Moi's canvas itself, where the check can not see, nor what it does under the pointer or with the keyboard on it, which has not been seen and the port's does not do; and **Clipboard unavailable**, which Moi's headless host never says; in a window the port says it when aether-ui's `clipboard_write` answers that the text was not taken, which no step makes happen.

## The picture

```sh
./shot.sh palette
```

[`shot.sh`](../shot.sh) runs the port with no window and asks aether-ui's test driver for a screenshot.
