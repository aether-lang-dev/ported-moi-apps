# What the port finds missing

Translating moi's apps finds what Aether, its standard library, aether-ui
(AeVG with it) and ae3d have no short way to say. Each gap goes here when it
is met, with the app that found it, what the port did, and where it stands.
A gap fixed upstream stays, marked fixed.

## Aether, the language and compiler

| Gap | Found by | What the port did | Status |
|---|---|---|---|
| A call takes one trailing `callback` block: `run(t) callback { ... } callback \|tag: string\| { ... }` is refused (E0100, "'callback' is a reserved keyword"). moi's `(view/run initial update view)` hands over two functions at once | `moi_ui.ae`'s `run`, on 0.1010.0 | three words: `on_view() callback { ... }`, `on_message() callback \|tag\| { ... }`, then `run(title)` | Open: not checked against the language reference, not sent upstream |
| A slice of slices can not be made empty again: `make([][]int, 0)` is refused (E0100, "expected an enum name inside `[...]`"), though `var kids: int[][] = []` declares one | `moi_ui.ae`, the elements made fresh for each view, on 0.1010.0 | no list of children kept: an element's children are found by their parent | Open: not checked against the language reference, not sent upstream |

## Aether, the standard library and contrib

| Gap | Found by | What the port did | Status |
|---|---|---|---|

## aether-ui, and AeVG

| Gap | Found by | What the port did | Status |
|---|---|---|---|

## ae3d

| Gap | Found by | What the port did | Status |
|---|---|---|---|
