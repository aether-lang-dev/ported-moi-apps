# Controls

Run `moi run examples/reading.moi --target windows` or build the same [reading log](../examples/reading.moi) for Android. It keeps two independent counts and swaps themes while preserving the selected unit.

## Complete a form

Start with the [small form](../examples/form.moi) for a single required field. The [booking screen](../tests/control-form.moi) combines keyboard submission, validation, suggestions, a menu and a simulated save. It imports the optional [moi-forms](https://github.com/moi-meta/moi-forms) package. The controls work with any validator that returns a list of `(key . message)` pairs.

```scheme
(ui/form
  (ui/column (options (gap :sm))
    (ui/field "Name" (key :name) (value m.name)
      (on-change (state/event-fn :name)))
    (ui/number-field "Tickets" (key :tickets) (value m.tickets)
      (on-change (state/event-fn :tickets)))
    (ui/button "Book" (on-click '(submit))))
  (content-padding 12) (on-submit '(submit))
  (errors m.errors) (attempt m.attempt) (pending m.pending?))
```

1. Keep input strings in the model. `ui/number-field` requests a numeric keyboard. Parse and validate the string on submission so an empty field or a partially typed value remains editable. For a bounded quantity, `ui/stepper` takes numbers and sends the next value. Its buttons stop at the limits.
2. Handle both Enter and the button in the same event. Single-line fields inherit `on-submit` from the form unless they have their own handler. A text area keeps Enter for newlines.
3. Return at most one nonempty error string per key. For example, `'((tickets . "Enter 1 to 12"))` attaches to `(key :tickets)`. Give validated fields distinct, stable keys within the form. Nested forms manage their own fields. Clear a stale error when the user corrects that field.
4. Change `attempt` to a fresh integer on each failed submission. moi reveals and focuses the first enabled invalid field in screen order, regardless of the order of the errors. Leaving the value unchanged lets the user move elsewhere. Short messages can wrap across up to three lines. Longer text can be shortened visually, so put the correction first. The full message remains available to assistive clients. Use `#f` to display errors without moving focus.
5. Set `pending` while a save runs and guard the submit event in your reducer against repeated requests. The form disables interaction until the result arrives. On failure, return the errors with a non-false attempt when clearing pending. On success, clear the errors and show the result.

The form owns a vertical viewport. Give it a bounded area and put the fields in its child. Overlay scrollbars leave the content width unchanged. To reproduce this workflow on a device, see [testing the controls](testing.md#application-controls).

## Choose and filter

Use key and label pairs such as `'((aisle . "Aisle") (window . "Window"))`. Keys must be distinct symbols, strings or fixnums. Labels can change with the language. Keep selection, query text and disclosure in the model. A callback such as `(state/event-fn :seat)` constructs a message, so keep it free of side effects.

- `ui/segmented` shows a short, mutually exclusive set. When there is room, the segments share a row according to label width. On a narrow screen they stack without losing selection or focus. Arrow keys move and select. Use `ui/chip` for individual filters that toggle independently.
- `ui/list-tile` provides a full-row action with optional secondary text. `ui/selectable-list` accepts one key, a list of selected keys or `#f`. Arrow keys move focus and Enter activates a choice. The reducer decides which keys remain selected. For a large collection, use tiles inside `ui/lazy-column`.
- `ui/autocomplete` filters labels by case-insensitive substring. `ui/combobox` adds an explicit toggle to browse matches. Open on edit, handle `on-select` by updating the text and closing the list, and handle `on-dismiss` to close on Escape. Down moves into the results. Closing them returns focus to the input.

```scheme
(ui/combobox "City" (items cities) (value m.city) (expanded m.matches?)
  (on-change (state/event-fn :city)) (on-select (state/event-fn :match))
  (on-toggle '(suggest)) (on-dismiss '(dismiss)))
```

## Show more detail

Use `ui/menu` for commands or `ui/popover` for custom content. Wrap the page and pass the key of a unique visible trigger as `anchor`. An unsized popover measures its content height and uses up to 280 units of width. A panel can flip above the trigger and stays within the available area. A root overlay dims the whole window, including safe-area margins. A nested overlay stays inside its parent. Close a menu by setting `expanded` to `#f`, or a popover by setting `content` to `#f`. Handle `on-dismiss` for Escape and outside taps. Use `(dismiss-on-outside #f)` to require an explicit action. Focus returns to the previous control when the overlay closes.

Use `ui/section` for independent disclosures. For one open panel at a time, `ui/accordion` calls `render` only for the selected key and proposes `#f` when it collapses.

Place chips in `(ui/wrap …)` to let longer labels use extra space before wrapping. Set `item-width` only when you want a common slot width. A `ui/divider` separates groups. Give `ui/avatar` a full accessible name alongside the initials and keep a `ui/badge` short. Use `ui/status` with `:empty`, `:loading` or `:error` and offer an action when there is a next step, for example `(ui/status "Offline" (kind :error) (action (ui/button "Retry" (on-click '(retry)))))`.

## Connect a value to a view

Import `moi/view` to use the `view/` constructors. Each interactive element has a stable key, a readable name, and a message or message constructor. Apply the message to your model or signal, then provide the new value to the next view.

```scheme
(view/column 'reading 8 'center
  (view/switch 'theme "Dark theme" dark? '(toggle-theme))
  (view/row 'units 6 'center
    (view/radio 'pages "Pages" (eq? unit 'pages) '(unit pages) 'units)
    (view/radio 'minutes "Minutes" (eq? unit 'minutes) '(unit minutes) 'units))
  (view/slider 'read "Read today" amount 0 goal 1
    (fn [n] (list 'amount n)))
  (view/progress-bar 'goal "Daily goal" (/ amount goal)))
```

| Constructor after key and name | Behavior |
| --- | --- |
| `view/switch checked? message` | Tap, Space or Enter requests a toggle. The thumb follows the checked value and respects reduced motion. |
| `view/radio checked? message [group]` | Give related options a common group identifier unique to the mounted screen. Arrow keys move focus and select the next enabled option, wrapping at either end. Keep the selection in the model. |
| `view/slider value low high step change` | Use finite values, increasing endpoints and a positive step. A tap or horizontal drag maps to the nearest tick. Arrows move by one tick, Page Up and Page Down by ten. Home and End reach the endpoints. |
| `view/progress-bar fraction` | Show a read-only value from zero to one. The indicator appears in the accessibility tree and stays out of the tab order. |
| `view/choice text expanded? message` | Display a selected string and announce a combo box. The message opens or closes your list of options. |

Use `view/direction` with `'rtl` to reverse the slider and horizontal arrow keys. A vertical swipe starting on a slider can still scroll a parent viewport. A horizontal drag keeps control of the slider when the pointer leaves it.

Wrap a slider in `(view/slider-preview preview slider)` to defer an expensive operation such as seeking in a movie. During a drag, `preview` receives the latest tick, or `#f` on cancellation or loss of window focus. Display that temporary value until release. The slider’s normal change callback receives the final tick once, even if the preview already shows it. Taps, keyboard input and accessibility actions still use the normal callback directly.

## Custom appearances

Wrap a control in `(view/paint painter element)`. The painter receives the tree and mounted node. It can read `view/node-value`, `view/node-selected?` and `view/node-theme`. For a slider, `view/node-range` returns `(low high step)` and `view/slider-track` returns the same bounds used for hit testing. Draw a visible focus indication when `view/focus-visible?` applies. The control keeps its role, input handlers, name and disabled state.

Custom drawing stays inside the control's bounds. A button keeps its usual height inside a taller inset. To make the whole inset child interactive, use `(view/size #f #f (view/paint draw-card button))` inside the sized row. [Folio](../examples/folio/folio/view.moi) uses this pattern so the title and both preview lines share the button's paint area and tap target.

Android exposes a switch, radio button, seek bar, progress bar or spinner, with range values where appropriate. Windows exposes the corresponding MSAA roles, including a check button for the switch. Assistive clients can set the slider value on either platform. The reading log demonstrates each range changing in response to input.

## Search, options and dates

In `.moi`, import `moi/controls`. In Scheme, import `(prefix (moi controls) controls/)`. These controls combine ordinary UI elements. Their input arguments represent the current state. Message constructors should be pure because the view can call them while building an action.

```scheme
(controls/search-field 'query "Search notes" text (fn [s] (list 'query s)))
(controls/dropdown 'place "Room" '((a . "Atrium") (b . "Balcony"))
  place open? '(toggle) (fn [key] (list 'choose key)))
(controls/date-picker 'day "Visit" '(2024 2 29) (fn [ymd] (list 'date ymd)) 1)
(controls/time-picker 'clock "Start" 570 (fn [minutes] (list 'time minutes)))
```

- A nonempty search field includes a clear button that sends the empty string. The field keeps its identity as the button appears. See [Folio](../examples/folio/folio/view.moi).
- The dropdown requires a unique key for each nonempty label and a selected key present in the list. Update `open?` in response to the toggle and close it on selection. A short list opens inline. Longer lists scroll within the dropdown.
- The date picker uses a Gregorian `(year month day)` list, years 1 through 9999 and English weekday and month labels. The optional week start ranges from 0 for Sunday to 6 for Saturday. Moving to another month selects the same day or the last available day. A date represents a civil day without any time zone conversion.
- The time picker edits whole minutes since midnight, from 0 to 1439, using independent hour and minute sliders. 570 displays as 09:30.

Use `view/text-button` for a borderless button with the same arguments and semantics as `view/button`. It shows its background on hover, press, keyboard focus or selection. Use `view/accessible-name` on short buttons such as an arrow or day number. The name appears in the platform accessibility tree while the visible caption stays compact. Read it with `view/node-accessible-name`. Place tall pickers in a vertical `view/scroll-view` on small screens.

## Responsive layouts and overlays

[Studio](../examples/studio.moi) is a rehearsal planner that combines a calendar, room grid, time picker and confirmation flow. Run `moi run examples/studio.moi --target windows` and resize the window. Pass the available content width after padding. Use `view/run-viewport` for edge-to-edge sheets. Size the page controls from the safe area and let the overlay cover the viewport. For a layout contained entirely in the safe area, use `view/run-sized`.

```scheme
(controls/split-view 'panes width 640 12 calendar details)
(controls/grid 'rooms width 146 104 8 room-buttons)
(controls/card 'summary 16 content)
```

`split-view` places equal panes side by side at or above the breakpoint and stacks them below it. Give the split a height when using it inside a vertical scroll view. `grid` chooses a column count from the available width, minimum cell width and gap. Its height follows the row count and cell height. Both keep the same keyed children through reflow. Cell contents are centered and constrained to their cell. Apply `(view/size #f #f child)` to fill it. `card` adds a solid themed surface with optional padding.

Use `(controls/tabs key items current choose)` for a row of destinations. `controls/navigation-bar` adds a padded surface. Both take the same key and label pairs as a dropdown. Use [the navigation model](navigation.md) for per-tab history and restoration.

```scheme
(controls/drawer 'side page (and menu-open? (view/size 264 #f menu)) '(close) 'left)
(controls/dialog 'prompt page (and asking? (view/size 300 200 prompt)) '(close))
(controls/bottom-sheet 'review page (and reviewing? (view/size #f 220 summary)) '(close))
```

Keep the wrapper mounted and supply `#f` while closed. The page stays mounted and becomes inert when a panel opens. The drawer uses a physical `'left` or `'right` edge, independent of text direction. Escape, [Android Back](navigation.md#android-back) and a scrim tap send the dismissal message. Include a visible close action in the panel. Pass a final `#f` to disable outside taps only.

For nested panels, wrap the base dialog in the sheet that should close first. Back can dismiss a panel during entry. During exit the panel absorbs another press so it cannot pop the page beneath. After the animation, focus returns to the previous control if it survives. The wrappers share the implementation in `(moi navigation ui)`.

For a sheet that reaches under Android's gesture bar, use `view/run-viewport` and put the safe area inside the overlay. `safe-content` sizes the page to the safe rectangle and forwards Back and wheel actions. `sheet-panel` takes the desired content height, adds a themed background and reserves space for the system bars.

```scheme
(defn view [model screen safe]
  (controls/bottom-sheet 'review
    (controls/safe-content 'page safe (page model))
    (and (open? model)
         (controls/sheet-panel 'panel screen safe 180 (actions model)))
    '(close)))
```

## Loading and feedback

```scheme
(controls/loading 'results (and pending? "Opening notes…")
  (fn [] (results-view model)))

(controls/tooltip "Show the selected date and room"
  (view/button 'review "Review" '(review)))

(controls/toast 'notice "Restored")
(controls/snackbar 'notice "Archived" "Undo" '(undo))
```

`loading` displays a status label and three placeholder shapes while its status is a string. The placeholders stay out of the accessibility tree. Passing `#f` builds the content and forwards its Back and wheel handlers. Use `(controls/skeleton key height)` for individual placeholders in a custom layout.

Keep tooltips short. A hint appears near its control on hover, keyboard focus or pointer press. It is also part of the accessible name. The tooltip takes no focus.

Place a toast or snackbar last in a bottom-aligned stack to show it over content. Both consume taps on the notice while allowing interaction elsewhere. Set their lifetime in the model. Studio uses keyed `after` timers to clear notices, replacing an earlier dismissal when another action arrives. Keep essential actions available elsewhere or keep the notice mounted until dismissed. Reduced motion skips the entry slide.
