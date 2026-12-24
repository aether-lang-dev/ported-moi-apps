# Form

A form: a name, a checkbox and a reset. Enter submits it. An empty name is refused with an error under the field, and a good one is saved by a timer of 0.6 seconds, during which the form says it is saving and can still be typed in.

Ported to [Aether](https://github.com/aether-lang-dev/aether) from Mohammadreza Hajianpour's [Moi](https://github.com/aether-lang-dev/ported-moi-apps/tree/upstream), where it is [`examples/form.moi`](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/form.moi) in Chez Scheme.

![Form, the Aether port](screenshot.png)

The port, with the checkbox ticked.

| | |
|---|---|
| Moi's source | [`examples/form.moi`](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/form.moi) |
| The port | [`form.ae`](form.ae), written by [the translator](../tools/aether.ss) and not by hand |
| What the translator is told | [`port.inc`](port.inc): the source, the window's title, and the steps of the check |
| Checked | 9 steps, the same from both: see below |

## The view, as blocks

A view here is nested blocks that read as a description of the screen and are code that runs: the style aether-ui calls a [DSL with Scope](https://github.com/aether-lang-dev/aether-ui/blob/main/docs/guide/dsl-with-scope.md) ([more in the ports' README](../README.md#views-as-blocks)). This is the whole view, in [Moi](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/form.moi) and in [`form.ae`](form.ae):

```scheme
(defview view [model]
  (let [empty? (string=? model.name "")]
    (ui/form
      (ui/column (options (gap 10))
        (ui/spacer)
        (ui/text (format "Hello, ~a~a" (if empty? "moi" model.name)
            (if model.excited? "!" ".")))
        (ui/field "Your name" (key :name) (value model.name)
          (on-change (state/event-fn :rename)))
        (ui/checkbox (key :excited) (label "Add excitement") (checked model.excited?) (on-change '(toggle)))
        (ui/button "Reset" (disabled (and empty? (not model.excited?)))
          (on-click '(reset)))
        (if model.pending? (ui/status "Saving" (kind :loading)) (ui/spacer)))
      (key :page) (content-padding 20) (on-submit '(submit))
      (errors model.errors) (attempt model.attempt) (pending model.pending?))))
```

```aether
view(model: Form) {
    empty = model.name == ""
    content_padding(20.0, 20.0, 20.0, 20.0) {
        form("page", model.errors, (model.attempt ?? 0), model.pending, msg("submit")) {
            column("column", 10.0, "center") {
                spacer("spacer#0")
                label("text#0", "Hello, ${if empty { "moi" } else { model.name }}${if model.excited { "!" } else { "." }}")
                field("name", "Your name", model.name, msg("rename"))
                checkbox("excited", "Add excitement", model.excited, msg("toggle"))
                disabled(empty && !model.excited) {
                    button("button#0", "Reset", msg("reset"))
                }
                if model.pending {
                    status("status#0", "loading", "Saving")
                } else {
                    spacer("spacer#1")
                }
            }
        }
    }
}
```

The blocks are code, so what is on screen is decided by ordinary statements: a local, `empty`, worked out before anything is built; an `if` that puts either a "Saving" status or a spacer in the column; `disabled(...) { ... }` around the one button it applies to. The `form` block is what Enter and the errors belong to: the field inside it finds its form the same way a child finds its parent.

## Running it

From the root of this repository:

```sh
./port.sh form
```

```sh
form/build/form
```

The first translates Moi's source, builds it and checks it; the second opens the window. To build it without the check, which is the slow part, `./port.sh --skipTests form`: the port is then built and not held to Moi's. What `port.sh` needs is in [the ports' README](../README.md#running-it).

Type a name, press Enter, and press Enter on an empty field.

## How it is checked

`port.sh` runs Moi's own app, with no window, and the port through the same 9 steps, and compares what each has on screen after every one: each element's place, size, state and name. They must be the same to the letter. The steps are the `taps` of [`port.inc`](port.inc). What this does not cover is in [the ports' README](../CHECK.md).

## The picture

```sh
./shot.sh form 46,343
```

[`shot.sh`](../shot.sh) runs the port with no window and asks aether-ui's test driver for a screenshot.
