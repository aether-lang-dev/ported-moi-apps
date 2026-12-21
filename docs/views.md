# Views with named properties

Start a screen with `moi/ui`. Use `moi/view` to run the app, memoize parts
of the screen or apply a [lower-level modifier](ui.md). Both libraries build
the same elements and send the same events. Use `moi/view/tree` for headless
inspection and tests. For custom artwork, put a [canvas](canvas.md) in the
layout or give a control a `paint` procedure to keep its input and semantics.

For an Android SDK widget, place a sized [`view/native-view`](native-views.md) directly among these children. Put `view/native-dock` in a root stack for a measured footer. Choose a fallback when `(view/native-views?)` is false.

Try [Tasks](../examples/tasks) for a runnable side-by-side comparison. When an element needs to keep focus or animate across a list reorder, use its stable task ID as the key. Use [signals](reactive.md) for independent updates and [motion](motion.md) for transitions.

In applications written for 0.35–0.37, replace `(prefix (moi container) container/)`
with `moi/view` and use `view/` at call sites. In 0.34 and earlier, the positional
library was `(moi ui)` and the named-property library was `(moi views)`.
Use `moi/view/tree` in headless tests. The old container and tree names remain
available to existing apps and pinned packages. In Scheme libraries use
`(prefix (moi ui) ui/)` and `(prefix (moi view) view/)`.

```scheme
(import
  moi/ui
  moi/view)

(defevent update [count event]
  (on :add []
    => (+ count 1))
  (else => count))

(defview view [count]
  (ui/inset
    (ui/column (options (gap :md))
      (ui/spacer)
      (ui/text (format "Count ~a" count) (font-size :title) (color :primary))
      (ui/button "Add one" (on-click '(add)))
      (ui/spacer))
    (padding 16)))

(view/run 0 update view)
```

A property belongs to the enclosing form. You need no `key`, `on-click` or
`size` function in scope. Each supplied expression runs once per construction.
Keep expressions pure. The expander applies modifiers in a fixed order, so
reordering properties never changes their precedence. It reports unsupported,
repeated, missing or conflicting properties and checks the number of arguments.

## Choose a form

| Layout | How to use it |
| --- | --- |
| `ui/row`, `ui/column` | Put group properties before children in `(options (gap :sm) (align :center))`. These are the defaults. |
| `ui/wrap` | Children wrap in reading order. Width defaults to 112 units and grows for chip labels. Set `(options (item-width 132) (gap :sm))` for uniform slots. A child’s own width takes precedence. |
| `ui/stack` | Layer children in paint order. `(options (horizontal :center) (vertical :center))` shows the defaults. |
| `ui/inset`, `ui/card` | Pass one child. Insets require `padding`. Cards default to `:lg` padding and accept `finish` (`:solid` or `:glass`) and `corner-radius`. |
| `ui/spacer` | Share available space with other flexible children. |
| `ui/scroll-view` | One child and an optional `axis`, either `:vertical` (default) or `:horizontal`. |
| `ui/lazy-column` | Pass items, `item-key` and `render`. Use a vector to avoid copying a list. Set `row-height` to a positive extent (default 56) or a `view/estimated-height` description. |
| `ui/component` | Apply properties to the root of an existing element, including a `view/memo`, without adding a node. |
| `ui/canvas` | Pass a painter receiving the tree and node. Set the bounds with `size` or `at`. |

| Control | Values and events |
| --- | --- |
| `ui/text` | String with optional `font-size`, `font-weight`, `color` and `type-style`. |
| `ui/button`, `ui/text-button` | Label and an `on-click` message. Use `selected` for the active action. |
| `ui/icon-button` | Built-in symbol or SVG path and an `on-click` message. Give assets a `name`. Include the item title when actions repeat. |
| `ui/checkbox` | `checked` and an `on-change` message. Use `label` for visible text or `name` for a standalone checkmark. The default name is “Complete task”. |
| `ui/switch`, `ui/radio` | Label, `checked` and an `on-change` message. Give radio peers the same `group` for keyboard navigation. |
| `ui/field`, `ui/text-area` | Label, string `value` and `on-change` procedure. Optional `leading` and `trailing` elements, `validation-error` and `on-submit` message. A single-line field accepts `input-mode` (`:text`, `:password`, `:email` or `:number`). |
| `ui/search-field` | Label, `value` and an `on-change` procedure. The clear action proposes an empty string. |
| `ui/slider` | Label, numeric `value`, `min`, `max`, positive `step` and an `on-change` procedure. Use `on-preview` for provisional values during dragging. |
| `ui/progress-bar` | Label and a `value` between 0 and 1 inclusive. |
| `ui/choice` | Label, current display string in `value`, `expanded` flag and `on-click` message. |
| `ui/dropdown` | Label, `items` as key/label pairs, selected key in `value`, `expanded` flag, `on-toggle` message and an `on-change` procedure taking a key. |
| `ui/date-picker`, `ui/time-picker` | Label, `value` and `on-change` procedure. Use `(year month day)` or minutes since midnight (0–1439). Set `week-start` from Sunday (0) to Saturday (6) for dates. |
| `ui/form` | One child. Set `errors`, `attempt`, `pending` and `on-submit` to [coordinate validation and focus](controls.md#complete-a-form). |
| `ui/number-field`, `ui/stepper` | The field edits a string. The stepper accepts a numeric `value`, `min`, `max` and optional positive `step`. Both use `on-change`. |
| `ui/segmented`, `ui/selectable-list` | Pass key/label pairs, `value` and `on-change`. The list also accepts multiple selected keys. |
| `ui/chip`, `ui/list-tile` | Label and `on-click`. A chip accepts `selected` and a tile accepts a secondary `detail` string. |
| `ui/autocomplete`, `ui/combobox` | Pass a label, `items`, text `value`, `expanded`, `on-change`, `on-select` and `on-dismiss`. Set `empty-text` to localize the fallback. The combo box also requires `on-toggle`. |
| `ui/menu`, `ui/popover` | Pass the page, `anchor` key and `on-dismiss`. Menus use `items`, `expanded` and `on-change`. Popovers take `content` or `#f`. |
| `ui/section`, `ui/accordion` | A section needs a title, `expanded`, `on-toggle` and `content`. An accordion needs pairs, an open key or `#f` in `value`, `render` and `on-change`. |
| `ui/divider`, `ui/badge`, `ui/avatar` | A divider accepts `axis` (default `:horizontal`). Supply badge text or avatar initials and an accessible avatar `name`. |
| `ui/status` | Pass a message, `kind` (`:empty`, `:loading` or `:error`) and an optional `action` element. |
| `ui/dialog`, `ui/bottom-sheet`, `ui/drawer` | Base element, `content` and `on-dismiss` message. Drawers also require `side` (`:left` or `:right`). |

### From a positional field to named properties

These versions of [Daybreak’s title editor](../examples/daybreak/day/editor.moi)
send identical messages. The change procedure builds an event from the next
string. Submit sends a fixed message.

```scheme
(view/autofocus
  (view/on-submit '(save)
    (view/field :title "Task name" value (state/event-fn :title))))

(ui/field "Task name" (key :title) (value value)
  (on-change (state/event-fn :title)) (on-submit '(save)) (autofocus #t))
```

### Scroll a collection and show a sheet

```scheme
(defview library [tasks editor]
  (ui/bottom-sheet
    (ui/lazy-column tasks
      (item-key Task-id)
      (render (fn [task]
          (ui/button task.title (on-click (list 'edit task.id)))))
      (row-height 52) (content-padding 0 0 0 12))
    (content editor)
    (on-dismiss '(close))))
```

Keep the overlay mounted. Pass `#f` as `content` when closed so focus can
return to the same base control. Outside taps dismiss by default.
`(dismiss-on-outside #f)` leaves Android Back and Escape available.

Scroll indicators overlay the content and fade after scrolling or edge
hover. `(scroll-indicators :always)` and `:never` override `:auto`. Give
`content-padding` one inset or four in start, top, end, bottom order.
Use either `(scroll-to offset revision)` or `(scroll-by delta revision)`.
Change the revision to issue a fresh request.

### Common properties

- **Layout** uses `(size width height)` and `(offset x y)`, or `(at x y width height)` by itself. `(clip-children #t)` limits descendants to their parent.
- **Appearance** inherits `theme` and `direction`. Use theme tokens or numbers for sizes and spacing. `:primary` follows the theme accent. Font weights are `:normal`, `:medium`, `:semibold` and `:bold`. See [themes](themes.md).
- **Input** includes `disabled`, `inert`, `gestures` and `on-wheel`. A root can handle `on-back`. Modal hosts use `on-dismiss`. Request `autofocus` on an enabled control when it mounts. See [interaction and gestures](ui.md).
- **Accessibility** uses `accessible-name` for a label and `accessible-description` for supplementary help. Name a layout with `semantic-group`, mark duplicate labels as `decorative` and use `live-region` for status changes. See [accessibility](ui.md#accessibility) for the reading order and platform limits.
- **Motion** uses `animate` and `shared`. Keep item keys stable so changes affect the intended element.

See [settings](../examples/themes.moi), [Folio’s search and dialogs](../examples/folio/folio/view.moi)
and [Sona’s library](../examples/sona/sona/collection.moi). Sona keeps its custom
row painting and Daybreak keeps its illustrated header. A diagram can use
`ui/canvas` alongside regular controls without giving up its drawing code.

## Keep identity stable

Omit keys for static children of `ui/row`, `ui/column` and `ui/stack`. The compiler counts unkeyed occurrences of each constructor
within that parent. Renamed imports work too. Each key becomes a private
symbol constant. No ID generator runs while drawing a frame.

```scheme
(ui/row
  (ui/text "Subtotal")
  (ui/spacer)
  (ui/text amount))
```

Changing the amount or inserting a button leaves both labels in their
original slots. Each branch of a direct `if` has its own slots, so switching
branches cannot move focus into a different control. Explicitly keyed
siblings and `ui/each` consume no slots. An ordinary symbol or string such
as `"text#0"` stays distinct from a generated key with the same display name.

**Give an element an explicit key when its identity must follow data.**
Inserting another unkeyed label before the amount changes its occurrence.
If that matters, use `(ui/text amount (key :amount))`. The same rule applies
to fields that should keep focus when moved. Use explicit keys for test
selectors and persistent item IDs for collections. Duplicate explicit keys
among siblings are errors, including collisions between a list and a static child.

```scheme
(defview task-list [tasks move?]
  (ui/column (options (gap 12))
    (ui/each [task tasks] (key task.id)
      (ui/component (task-card task)
        (animate (and move? :spring))))))
```

`ui/each` in a row, column or stack splices a list of children. It requires a key
expression and assigns that key to the root returned for each item. Use a
persistent item ID. A list index changes meaning when an item moves.

A `defview` whose body is one unkeyed `ui/` constructor can also repeat
directly in a row, column or stack. Its name identifies the kind of child.
`ui/component` forwards the child's identity unless you override it.
Helpers that return an arbitrary element, memoized views and positional
`view/` constructors keep their own keys. If two such results share a
key, override one with `(ui/component (badge task) (key :preview))`.
Keep the parent and element kind stable to preserve mounted state.

**Upgrading from 0.66 or earlier.** If a test or handler used a constructor
symbol such as `:button` to find an unnamed node, add `(key :button)` to
that control. Treat automatic keys returned by `view/node-key` as opaque.
The [inspector](development.md) displays their origin and readable names.

`:spring` selects the theme's `:bounce` curve. You can also pass a motion
token, a [curve](motion.md) or `#f` to turn the transition off. Retargeting
starts from the current position. Reduced motion settles immediately.

## What Chez compiles

```scheme
(ui/text task.title (key :title) (font-size 16) (font-weight :medium))
;; Equivalent with moi/view/tree
(tree/typography 16 :medium #f (tree/label :title task.title))
```

Named properties keep the title next to its style and give the omitted
color a default. Explicit constructors expose every argument for code that
builds elements programmatically. The [expansion test](../tests/views.ss)
uses fixed inputs for a task card and a settings screen, expands both forms in one Chez
environment and compares the results with `equal?`. Both produce the same
calls, including the spring token, with no runtime property parser.
