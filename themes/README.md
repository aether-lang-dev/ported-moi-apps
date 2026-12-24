# Themes

Moi's theme studio: a small preview, a heading that greets whoever's name is typed, a field and two boxes, and over it a control that puts the whole page in Night, Day or High contrast. **Square corners** and **Larger type** each make a new theme out of the one chosen, and the preview is laid out and drawn again in it with what was typed still there.

Ported to [Aether](https://github.com/aether-lang-dev/aether) from Mohammadreza Hajianpour's [Moi](https://github.com/aether-lang-dev/ported-moi-apps/tree/upstream), where it is [`examples/themes.moi`](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/themes.moi) in Chez Scheme.

![Themes, the Aether port](screenshot.png)

The port, in Day with square corners.

| | |
|---|---|
| Moi's source | [`examples/themes.moi`](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/themes.moi) |
| Moi's own notes | [`docs/themes.md`](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/docs/themes.md), where it is the theme studio |
| The port | [`themes.ae`](themes.ae), written by [the translator](../tools/aether.ss) and not by hand |
| What the translator is told | [`port.inc`](port.inc): the source, the window's title, and the steps of the check |
| Checked | 29 steps, the same from both: see below |

## The view, as blocks

A view here is nested blocks that read as a description of the screen and are code that runs: the style aether-ui calls a [DSL with Scope](https://github.com/aether-lang-dev/aether-ui/blob/main/docs/guide/dsl-with-scope.md) ([more in the ports' README](../README.md#views-as-blocks)). This is the whole view, in [Moi](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/themes.moi) and in [`themes.ae`](themes.ae):

```scheme
(defview view [model]
  (def name model.name)
  (defview preview []
    (ui/column
      (ui/text (if (string=? name "") "Hello, moi!" (format "Hello, ~a!" name)) (type-style :title))
      (ui/field "Your name" (key :name) (value name) (on-change (state/event-fn :rename)))
      (ui/checkbox (key :shape) (label "Square corners") (checked model.square?) (on-change '(shape)))
      (ui/checkbox (key :scale) (label "Larger type") (checked model.large?) (on-change '(scale)))))
  (ui/inset
    (ui/stack
      (ui/column (options (gap :md) (size (layout/flex 1 0 460) #f) (animate :move))
        (ui/spacer)
        (ui/text "Theme studio" (type-style :display))
        (ui/segmented '((night . "Night") (day . "Day") (contrast . "Contrast"))
          (value model.palette) (on-change (state/event-fn :palette)) (size #f 64))
        (ui/card (preview) (finish :glass) (size #f (if model.large? 286 260)))
        (ui/button "Reset preview" (key :reset) (on-click '(reset)))
        (ui/spacer)))
    (padding :lg) (theme (appearance model))))
```

```aether
view(model: Settings) {
    name = model.name
    themed(appearance(model)) {
        inset("inset", theme_space("lg")) {
            stack("stack", "center", "center") {
                transition("move") {
                    size(flex(1.0, 0.0, 460.0), fill()) {
                        column("column#0", theme_space("md"), "center") {
                            spacer("spacer#0")
                            type_style("display") {
                                label("text#0", "Theme studio")
                            }
                            size(fill(), fixed(64.0)) {
                                segmented("segmented#0", ["night", "day", "contrast"], ["Night", "Day", "Contrast"], model.palette, msg("palette"))
                            }
                            size(fill(), fixed(if model.large { 286.0 } else { 260.0 })) {
                                surface("card#0", "glass", theme_space("lg")) {
                                    column("view/preview", theme_space("sm"), "center") {
                                        type_style("title") {
                                            label("text#0", if name == "" { "Hello, moi!" } else { "Hello, ${name}!" })
                                        }
                                        field("name", "Your name", name, msg("rename"))
                                        checkbox("shape", "Square corners", model.square, msg("shape"))
                                        checkbox("scale", "Larger type", model.large, msg("scale"))
                                    }
                                }
                            }
                            button("reset", "Reset preview", msg("reset"))
                            spacer("spacer#1")
                        }
                    }
                }
            }
        }
    }
}
```

What a block sets can be worked out, and what is inside it can ask for it. `themed(appearance(model))` is given a theme that a function of the app's has just made, [`appearance`](themes.ae), out of Night, Day or High contrast with some of its sizes changed. And `theme_space("sm")` is not a number yet where it is written: it is the gap named `sm` in whatever theme the column is in when it is made, 8 as a rule and 10 once **Larger type** is ticked. So the same blocks lay out differently from one run of the view to the next, with nothing in them said twice. (`segmented` is one word for a panel, a row and three buttons; Moi's `preview`, a view inside the view, is written out where it is used.)

## Running it

From the root of this repository:

```sh
./port.sh themes
```

```sh
themes/build/themes
```

The first translates Moi's source, builds it and checks it; the second opens the window. To build it without the check, which is the slow part, `./port.sh --skipTests themes`: the port is then built and not held to Moi's. What `port.sh` needs is in [the ports' README](../README.md#running-it).

Type a name, choose a palette, and tick **Square corners** and **Larger type**. **Reset preview** puts it all back.

## How it is checked

`port.sh` runs Moi's own app, with no window, and the port through the same 29 steps, and compares what each has on screen after every one: each element's place, size, state and name, with its type's size, its corners' radius and its text's colour, which are what a theme changes. They must be the same to the letter. The steps are the `taps` of [`port.inc`](port.inc): each palette by the pointer and by the arrow keys, which go round the three; a name typed; both boxes ticked and unticked, in each palette; Tab and Enter; Reset; and five more in a window 240 wide ([`fixtures-narrow/`](fixtures-narrow/)), where the three names have less room than they ask for. What this does not cover is in [the ports' README](../CHECK.md).

Not covered here: the card's glass, which the port draws as a solid panel, as Moi does where it can not blur; the move of the column to its new place when its height changes, which is motion ([the ports' README](../CHECK.md)); and the three palettes one under another, which Moi does where they do not fit and there is room, and the port does too, but this app gives the control a height of 64 and so never has the room.

## The picture

```sh
./shot.sh themes 167,172 58,369
```

[`shot.sh`](../shot.sh) runs the port with no window and asks aether-ui's test driver for a screenshot.
