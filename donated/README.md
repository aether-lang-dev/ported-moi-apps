# Offered to aether-ui

What the ports have that aether-ui has asked for, put in the form it asked for
it in. Nothing here is used by a port.

## `icon_paths.ae`

27 of [moi-icons](../packages/moi_icons/)' 32 icons as path data on a 24 by 24
grid. Five are left out, aether-ui having its own: `close`, `search`, `check`,
`heart` and `filled`, a heart filled. Seven have both a part that is filled and
a part that is stroked (`film`, `next`, `playlist`, `previous`, `queue`,
`silent`, `sound`), so an icon is two paths, either of which may be `""`, and
how wide the stroke is. moi's strokes are from 1.67 to 2.83 wide on this grid,
with round ends and corners, where aether-ui's are 2.0.

Each was drawn 336 pixels wide by macOS, from this and from moi's SVG, and the
two compared: no pixel of 26 was other than it was by more than half. `one`
differs in its 1, whose stroke is 1.67 here and 1.54 there, so that each icon
has one width.

MIT, Copyright (c) 2026 Mohammadreza Hajianpour: see
[the licence](../packages/moi_icons/LICENSE), which has to go with them.

## A line of text in more than one script

For a drawing of text that asks the font what it has, which is how aether-ui
would do it; `moi_ui.ae` goes by ranges of Unicode (`runs_of`). `P` is a run
the font draws, as paths, and `S` one the system's own text draws. The runs
are worked out by grapheme clusters, for Open Sans, whose own table says what
it has. `<200D>` and the like are characters that are not seen by themselves.

| Case | Text | Runs expected |
|---|---|---|
| letters only | `Hello` | P`Hello` |
| an emoji between words | `Hi 👋 there` | P`Hi ` S`👋` P` there` |
| a family, one cluster joined by U+200D | `👨‍👩‍👧 ok` | S`👨<200D>👩<200D>👧` P` ok` |
| a flag, two regional indicators | `GB 🇬🇧!` | P`GB ` S`🇬🇧` P`!` |
| a skin tone | `👍🏽 yes` | S`👍🏽` P` yes` |
| a keycap: the font has the 1 and not U+20E3 | `1️⃣ first` | S`1<FE0F><20E3>` P` first` |
| a heart asked for as an emoji | `I ❤️ it` | P`I ` S`❤<FE0F>` P` it` |
| the same heart not asked for, which Open Sans has not | `I ❤ it` | P`I ` S`❤` P` it` |
| a tick and an arrow, neither in Open Sans | `✓ done → next` | S`✓` P` done ` S`→` P` next` |
| Greek and Cyrillic, both in Open Sans | `Ελλάδα Привет` | P, all of it |
| an accent of its own, U+0301 | `café open` | P, all of it |
| signs | `x² ≤ ½ €5` | P, all of it |
| Hebrew: the space between is theirs | `שלום עולם` | S, all of it |
| Persian | `سلام دنیا` | S, all of it |
| Persian with U+200C, which keeps two letters apart | `می‌خواهم` | S, all of it |
| Devanagari | `नमस्ते` | S, all of it |
| Thai | `สวัสดี` | S, all of it |
| Japanese, then Latin | `日本語 text` | S`日本語` P` text` |
| Hangul | `한국어` | S, all of it |
| **Not handled:** mixed direction | `Note: سلام (3) ok` | P`Note: ` S`سلام` P` (3) ok`, which puts the runs left to right; where they go is the bidirectional algorithm's to say |

`runs_of` gives these in every case but one: an arrow is in none of its
ranges, so `→` goes to the font, which has not got it.

On boxes: a character the font has not got is a box when drawn as a path, on
any platform. Drawn by the system's text, emoji are in colour on macOS. Linux
and Windows have not been tried.

## A lazy list whose rows are of different heights

What `moi_ui.ae` does (`measured_column`, and where `place` has
`els[h - 1].measured`), after moi's `tree.sls`.

- **How high a row is.** The app gives one estimate, used for every row not
  looked at yet. A row that is looked at is made and measured at the list's
  width, and its height kept.
- **Which rows are made.** Those in view, two before and two or three after.
  Measuring them may change which are in view, so it goes round again until
  no height changes.
- **What holds the position.** The row at the top of the view and how far into
  it the view starts, not a distance from the list's start. So when a row
  above is found to be another height than was thought, what is in view stays.
- **When the rows become others.** That row is found again by its key, first
  where it was and then anywhere. If it is gone, the row now at its index is
  taken. It asks every row its key, and does so only for lists of up to 2,048.
- **When the heights are forgotten.** When the width, the estimate or the
  number of rows changes, or the app says the rows are others. They are all
  the estimate again, and the top row still holds its place.
- **At the end.** A list scrolled to its end stays at its end as rows are
  measured or added, which is what a chat wants.
- **At the very start** nothing is held: a row added at the top is seen.

What to look out for:

- A row that shrinks to less than how far into it the view was: the offset is
  kept to within the row.
- A row made on the way to settling and not in view in the end has to be taken
  out again, or it is drawn and pressed.
- A row of no height never fills the view, so it is refused.
- How long the scroll bar is depends on the estimates, so its thumb changes
  size as rows are measured.
- Each layout goes over all the rows' heights. It has not been timed on a long
  list.
