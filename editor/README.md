# Editor

A draft in four fields: a note of several lines, which starts with Persian, Arabic and an emoji in it; an email, which is told when it has no @ and has a button to empty it; a number; and a password, shown as dots. The page is in the Day theme, or High contrast and larger type where the user has asked the system for them.

Ported to [Aether](https://github.com/aether-lang-dev/aether) from Mohammadreza Hajianpour's [Moi](https://github.com/aether-lang-dev/ported-moi-apps/tree/upstream), where it is [`examples/editor.moi`](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/editor.moi) in Chez Scheme.

![Editor, the Aether port](screenshot.png)

The port, as it opens.

| | |
|---|---|
| Moi's source | [`examples/editor.moi`](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/editor.moi) |
| Moi's own notes | [`docs/ui.md`](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/docs/ui.md), on fields, what goes inside one, and what a screen reader is told |
| The port | [`editor.ae`](editor.ae), written by [the translator](../tools/aether.ss) and not by hand |
| What the translator is told | [`port.inc`](port.inc): the source, the window's title, and the steps of the check |
| Checked | 30 steps, the same from both: see below |

## The view, as blocks

A view here is nested blocks that read as a description of the screen and are code that runs: the style aether-ui calls a [DSL with Scope](https://github.com/aether-lang-dev/aether-ui/blob/main/docs/guide/dsl-with-scope.md) ([more in the ports' README](../README.md#views-as-blocks)). This is the email, the number and the password, in [Moi](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/editor.moi) and in [`editor.ae`](editor.ae):

```scheme
(defn entry [i name mode]
  (view/input-mode mode (view/field i name (vector-ref model i) (change i))))
```

```scheme
(view/validation-error error-message
  (view/field-content #f
    (and (not (string=? email ""))
      (view/icon-button 'clear-email 'close "Clear email" '(change 1 "")))
    (view/accessible-description "Use an address with an @ sign" (entry 1 "Email" 'email))))
(entry 2 "Number" 'number)
(entry 3 "Password" 'password)
```

```aether
view_entry(i: int, name: string, mode: string, model: string[]) {
    input_mode(mode) {
        field("${i}", name, model[i], msg_n("change", i))
    }
}
```

```aether
validation_error(r1) {
    field_content() {
        accessible_description("Use an address with an @ sign") {
            view_entry(1, "Email", "email", model)
        }
        if !(email == "") {
            field_trailing() {
                icon_button("clear-email", "close", "Clear email", msg_of("change", [int_part(1), text_part("")]))
            }
        }
    }
}
view_entry(2, "Number", "number", model)
view_entry(3, "Password", "password", model)
```

A block need not add to the element it is written in. `field_trailing()` runs its block inside the field that was made just before it, in the room at that field's end: Moi hands `field-content` the button as an argument, and here the button is a block beside the field, under an `if`, so it is there only while there is something to empty. The words around the field say things about it and make nothing: `validation_error` what is wrong with it (`r1` is the message, or none), `input_mode` how it is typed in, `accessible_description` what a reader is told. `view_entry` is Moi's `entry`, a function inside the view, here a function of its own that is given the model too.

## Running it

From the root of this repository:

```sh
./port.sh editor
```

```sh
editor/build/editor
```

The first translates Moi's source, builds it and checks it; the second opens the window. To build it without the check, which is the slow part, `./port.sh --skipTests editor`: the port is then built and not held to Moi's. What `port.sh` needs is in [the ports' README](../README.md#running-it).

Type in the fields. An email with no @ is told so, and the button at its end empties it. `MOI_CONTRAST=1` and `MOI_TEXT_SCALE=1.5` before the second command are the High contrast theme and type half as large again, whatever the system says; without them the port asks the system.

## How it is checked

`port.sh` runs Moi's own app, with no window, and the port through the same 30 steps, and compares what each has on screen after every one: each element's place, size, state and name, and what is in each field, the password's as dots. They must be the same to the letter. The steps are the `taps` of [`port.inc`](port.inc): text typed in each field, Enter in the note, which is a new line, and in the email, which the field does not take while it is wrong; the email emptied by its button, after which the keyboard is still in the field; BackSpace, Tab, Reset; then six steps with more contrast and larger type ([`fixtures-large/`](fixtures-large/)), where the message under the email takes two lines, and five in a window 220 wide ([`fixtures-narrow/`](fixtures-narrow/)), where the page scrolls. What this does not cover is in [the ports' README](../CHECK.md).

Not covered here:

- What the user has asked of the system. Moi asks macOS whether contrast is increased and how large type is; the check does not ask this machine, and tells both sides the same, by `MOI_CONTRAST` and `MOI_TEXT_SCALE` ([`tools/aether/system.sls`](../tools/aether/system.sls) for Moi's). In a window the port asks the system too, by aether-ui's `high_contrast` and `text_scale`, and follows a change while it runs; aether-ui gives 1 for the size of type on macOS, which has no such setting there.
- The keyboard a field asks for. `email` and `number` choose a phone's keyboard in Moi and change nothing on a desktop; only `password` shows, as dots, in the check and in a window.
- Where the caret is, selecting, pasting and composing: the port types at the end of what is there ([the ports' README](../CHECK.md)).
- The first line of the note, which is Persian, Latin and digits together: in a window the system's text draws the whole of it, in reading order, so its Latin letters are in the system's font, which is how aether-ui means it. The check has no window and compares the text itself.
- What a screen reader is told (`semantic_group`, `decorative`, `accessible_description`): nothing reads the port's elements.

## The picture

```sh
./shot.sh editor
```

[`shot.sh`](../shot.sh) runs the port with no window and asks aether-ui's test driver for a screenshot.
