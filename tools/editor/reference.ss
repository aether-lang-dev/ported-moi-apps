(document! "test"
 '((test (("name" "body ..."))
    "Run a named test. Use a nonempty string and create fresh state inside the body. Project tests can select names with --filter."
    "Reports a pass or failure. No useful value." "(@ \"initial count\" (expect initial => 0))")
   (test-each (("name" "[arguments ...]" "[[values ...] ...]" "body ..."))
    "Run the body independently for each row, numbered from one. Rows must match the parameter count. Filtered rows do not evaluate inputs."
    "Reports one result per selected row." "(@ \"sum\" [a b n] [[1 2 3] [2 2 4]] (expect (+ a b) => n))")
   (expect (("predicate") ("actual" "=>" "expected"))
    "Require a truthy value or compare two values using equal?. Evaluates each operand once, actual first. Use (= x y) for numeric equality or (eq? x y) for identity."
    "Raises on failure with source context. No useful value on success." "(@ (reverse '(1 2)) => '(2 1))")
   (expect-near (("actual" "=>" "expected" "tolerance"))
    "Check that the absolute difference is at most the finite nonnegative tolerance."
    "Raises on mismatch. No useful value on success." "(@ (+ .1 .2) => .3 1e-8)")
   (expect-raises (("predicate" "expression"))
    "Evaluate the expression once and require an exception accepted by the predicate. Unexpected exceptions propagate."
    "Raises if the expression succeeds. No useful value on success." "(@ error? (error 'input \"invalid\"))")
   (with-fixture (("[name acquire release]" "body ..."))
    "Bind the acquired resource for the body and cleanup expression. Cleanup runs on exit even after an exception."
    "The body’s values on normal exit." "(@ [p (open-input-string \"ok\") (close-port p)] (expect (read p) => 'ok))")))

(document! "test/screen"
 '((mount "Lay out a component in a fresh headless tree at a logical width and height."
    "The mounted tree. No native window is created." "(@ page 400 800)")
   (render! "Reconcile a component into the existing tree with new dimensions. Pass the updated view explicitly."
    "The same tree after layout." "(@ tree page 400 800)")
   (node "Look up a mounted node by key. Missing or duplicate keys raise an error."
    "The matching node." "(@ tree :save)")
   (text "Read the name of the unique node with this key. This does not inspect rendered pixels."
    "The node’s name string." "(@ tree :save)")
   (send! (("tree" "event")) "Route an input event through a headless tree. The test drives the model update."
    "The resulting message or #f." "(@ tree '(down 20 20 0))")
   (tap! "Send a press and release at the center of the keyed node. Optional start time in seconds defaults to zero."
    "The release event's result." "(@ tree :save)")
   (advance! (("tree" "seconds")) "Advance mounted animations by a finite nonnegative interval. Does not wait for wall time."
    "The result of the tree animation step." "(@ tree .016)")
   (mount-at "Mount a fresh headless screen inside a layout/bounds rectangle, including its nonzero origin."
    "The mounted tree." "(@ page (layout/bounds 32 8 360 640))")
   (render-at! "Reconcile a mounted tree at the supplied logical bounds. Preserves keyed state."
    "The same tree after layout." "(@ tree page (layout/bounds 32 8 360 640))")
   (focused? "Check whether the unique keyed node owns input focus. Missing or duplicate keys raise."
    "A boolean, independent of the focus ring." "(@ tree :search)")
   (accessible-name "Read the accessibility label for a unique key, including explicit overrides."
    "The node's accessible name." "(@ tree :save)")
   (role "Inspect the semantic role of the unique keyed node. This does not query a native screen reader."
    "The role symbol." "(@ tree :save)")
   (pixel-differences "Count different pixels in packed RGBA8 frames. Each channel has an inclusive tolerance of 0–255. Supply decoded pixels."
    "The number of pixels with at least one channel outside tolerance." "(@ expected actual 400 800 2)")))

;; Entries are (name [call shapes] description result example). Procedures
;; use their declared parameters. Macros supply their public call syntax.
(document! "ui"
 '((wrap (("[(options ...)]" "children ...")) "Flow children onto new lines without reparenting them. Chips can grow to fit labels. Set item-width inside options to use a fixed default."
    "A wrapping group." "(@ (options (gap :sm) (item-width 108)) (%chip \"Work\" (on-click '(work))))")
   (form (("content" "properties ...")) "Group fields in a vertical viewport. Pass ordered errors from moi-forms and change attempt on failed submission to focus and reveal the first enabled invalid field. Pending disables input."
    "A scrolling form element." "(@ fields (errors issues) (attempt revision) (pending busy?) (on-submit '(save)))")
   (segmented (("items" "(value key)" "(on-change choose)" "properties ...")) "Choose one key from key and label pairs. The options stack when they need more space. Arrow keys move and select within the group."
    "A segmented single-choice control." "(@ units (value unit) (on-change choose-unit))")
   (chip (("label" "(on-click message)" "properties ...")) "Show a compact pill button. Keep its selected flag in the model."
    "A button element." "(@ \"Work\" (selected active?) (on-click '(work)))")
   (list-tile (("title" "(on-click message)" "properties ...")) "Present a button with a leading title and optional detail. The whole row is a single action."
    "A list row with button semantics." "(@ \"Sound\" (detail \"On\") (on-click '(sound)))")
   (selectable-list (("items" "(value selection)" "(on-change choose)" "properties ...")) "Show choices as rows. Give a key, a list of keys or #f as selection. Arrows focus rows. Activation sends the chosen key to the message constructor. Use a lazy column for large collections."
    "A column of selectable buttons." "(@ tags (value selected-tags) (on-change toggle-tag))")
   (autocomplete (("label" "(items pairs)" "(value text)" "(expanded flag)" "(on-change edit)" "(on-select choose)" "(on-dismiss message)" "properties ...")) "Match labels by case-insensitive substring. Edit receives text, selection receives the matching key. Open on input in the model, then close on selection or Escape."
    "An editable field with inline suggestions." "(@ \"City\" (items cities) (value query) (expanded open?) (on-change edit) (on-select pick) (on-dismiss '(close)))")
   (combobox (("label" "(items pairs)" "(value text)" "(expanded flag)" "(on-toggle message)" "(on-change edit)" "(on-select choose)" "(on-dismiss message)" "properties ...")) "Filter options by typing or toggle the list with the field accessory. Down moves into results, Enter selects a key and Escape asks the model to close."
    "A searchable field and a toggle with inline options." "(@ \"City\" (items cities) (value query) (expanded open?) (on-toggle '(toggle)) (on-change edit) (on-select pick) (on-dismiss '(close)))")
   (popover (("base" "(anchor key)" "(content panel-or-false)" "(on-dismiss message)" "properties ...")) "Place content beside a unique visible anchor. The panel fits its content height unless given a size. The panel flips above the anchor when space runs out. Pass #f when closed."
    "A modal host with focus restoration." "(@ page (anchor :more) (content panel) (on-dismiss '(close)))")
   (menu (("base" "(anchor key)" "(items pairs)" "(expanded flag)" "(on-change choose)" "(on-dismiss message)" "properties ...")) "Show a scrollable command menu at an anchor key. Handle selection and dismissal by clearing the expanded flag."
    "An anchored modal menu." "(@ page (anchor :more) (items actions) (expanded open?) (on-change pick) (on-dismiss '(close)))")
   (section (("title" "(expanded flag)" "(on-toggle message)" "(content element)" "properties ...")) "Expose a disclosure heading. Only an expanded section mounts its body. Pass #f while collapsed to skip building it."
    "A heading and an optional body." "(@ \"Advanced\" (expanded open?) (on-toggle '(toggle)) (content (and open? body)))")
   (accordion (("items" "(value key-or-false)" "(render builder)" "(on-change choose)" "properties ...")) "Expand one of the key and title pairs. Render receives only the expanded key. Toggle sends the next key or #f for collapse."
    "A column of disclosure sections." "(@ topics (value current) (render topic-body) (on-change choose))")
   (number-field (("label" "(value text)" "(on-change edit)" "properties ...")) "Request numeric input while keeping the raw string, including partial edits. Validate the text before converting it. Keyboard layout depends on the platform."
    "A single-line field in number mode." "(@ \"Price\" (value amount) (on-change edit))")
   (stepper (("label" "(value number)" "(min low)" "(max high)" "(on-change choose)" "properties ...")) "Adjust a finite value within inclusive limits. The positive step defaults to 1. End buttons disable at the bounds."
    "Two actions with a value label." "(@ \"Copies\" (value copies) (min 1) (max 10) (on-change set-count))")
   (divider (("properties ...")) "Draw a thin theme outline. A horizontal rule spans its container. Use a vertical rule between row children."
    "A decorative separator outside the tab order." "(@ (axis :vertical))")
   (badge (("text" "properties ...")) "Show a short text label in a pill that fits its text. Set size to override the default."
    "A noninteractive badge." "(@ \"New\" (size 64 36))")
   (avatar (("initials" "(name label)" "properties ...")) "Show initials in a rounded surface and expose the full name for accessibility. The default grows from 48 units for larger type."
    "An initials avatar." "(@ \"MK\" (name \"Mina K\"))")
   (status (("text" "(kind state)" "properties ...")) "Show an empty, loading or error message. Add an optional action such as retry. Loading adds a skeleton."
    "A status column." "(@ \"Offline\" (kind :error) (action (%button \"Retry\" (on-click '(retry)))))")))

(document! "ui"
 '((text (("string" "properties ..."))
    "Display a string as a label. Use a numeric font size or a theme token and a weight such as `:medium` or `:bold`."
    "A text element." "(@ \"Today\" (font-size :title) (font-weight :bold))")
   (button (("label" "(on-click message)" "properties ..."))
    "Show a button with a string label. Activation sends `message` to the update function. Use a quoted event list or construct one with `list`."
    "A button element." "(@ \"Save\" (on-click '(save)))")
   (icon-button (("icon" "(on-click message)" "properties ..."))
    "Use `:star`, `:plus`, `:close` or an SVG asset path. Supply `(name label)` for an asset. Activation sends the given event."
    "An icon button element." "(@ :star (name \"Favorite\") (on-click '(favorite)))")
   (checkbox (("(checked flag)" "(on-change message)" "properties ..."))
    "Show the model's boolean value. Toggling sends a message to update the model. Use `name` for a checkmark or `label` for visible checkbox text."
    "A checkmark element." "(@ (name \"Done\") (checked task.done?)\n   (on-change (list 'toggle task.id)))")
   (field (("label" "(value text)" "(on-change make-message)" "properties ..."))
    "Edit a single line of text. Supply the current string and a procedure that takes the proposed string and returns an event. Store the new value in your update function or return the unchanged model to reject the edit. Add (leading element) or (trailing element) for in-field actions."
    "A text field element." "(@ \"Name\" (value user.name)\n   (on-change (fn [s] (list 'rename s))))")
   (row (("[(options ...)]" "children ..."))
    "Arrange elements horizontally. Put group properties before the children. The default gap is `:sm` and alignment is `:center`. Static children get automatic keys by kind and occurrence. Give moving items stable IDs with `(key id)`."
    "A row element." "(@ (options (gap :md))\n  (%text \"Draft\") (%spacer)\n  (%button \"Save\" (on-click '(save))))")
   (column (("[(options ...)]" "children ..."))
    "Arrange elements vertically. Put group properties before the children. The default gap is `:sm` and alignment is `:center`. Static children get automatic keys by kind and occurrence. Give moving items stable IDs with `(key id)`."
    "A column element." "(@ (options (gap 12) (align :start))\n  (%spacer)\n  (%text \"Today\")\n  (%button \"Add\" (on-click '(add)))\n  (%spacer))")
   (spacer (("properties ..."))
    "Share unused space in a row or column. Repeated spacers get automatic keys. Place one on either side of a control to center it."
    "A flexible spacer element." "(%row (@) (%text \"Centered\") (@))")
   (card (("child" "properties ..."))
    "Wrap one child in a themed surface. Padding defaults to `:lg`. The finish can be `:solid` or `:glass`."
    "A surface element." "(@ (%text \"Summary\") (padding 16) (corner-radius 20))")
   (component (("element" "properties ..."))
    "Apply properties to the root of an existing element, keeping its children and avoiding an extra layout node."
    "The modified element." "(@ (task-card task) (key task.id) (animate :spring))")
   (stack (("[(options ...)]" "children ..."))
    "Layer children in paint order. Alignment defaults to :center on both axes. Static children get automatic keys by kind and occurrence."
    "A stack element."
    "(@ (options (horizontal :start) (vertical :end))\n  (%text \"Now playing\") (%spacer))")
   (inset (("child" "(padding space)" "properties ..."))
    "Reserve equal padding around one child and center it. Use logical units or a spacing token."
    "An inset element."
    "(@ (%text \"Settings\") (padding :lg))")
   (scroll-view (("child" "properties ..."))
    "Scroll and clip one child along a single axis. Indicators overlay the contents. Use a lazy column for large collections."
    "A scrollable viewport."
    "(@ (%column (%text \"First\") (%text \"Last\")) (scroll-indicators :auto))")
   (lazy-column (("items" "(item-key procedure)" "(render procedure)" "properties ..."))
    "Build only visible rows and a small buffer. Supply a stable item-key. A vector avoids copying the input list. The default row height is 56."
    "A virtualized column."
    "(@ tasks (item-key Task-id)\n  (render (fn [task] (%text task.title))) (row-height 52))")
   (canvas (("painter" "properties ..."))
    "Draw a custom region with a painter receiving the tree and node. Size the region and provide separate controls for interactive actions."
    "A canvas element."
    "(@ draw-chart (size 300 180))")
   (text-button (("label" "(on-click message)" "properties ..."))
    "Activate a text-only action with a pointer or keyboard. Supply the event to send."
    "A text button element."
    "(@ \"Cancel\" (on-click '(cancel)))")
   (switch (("label" "(checked flag)" "(on-change message)" "properties ..."))
    "Present an on/off setting. Toggle the model in response to the message."
    "A switch element."
    "(@ \"Sounds\" (checked enabled?) (on-change '(toggle)))")
   (radio (("label" "(checked flag)" "(on-change message)" "properties ..."))
    "Select one option. Give peers a common group and keep their selection in the model."
    "A radio button element."
    "(@ \"Name\" (group :sort) (checked by-name?) (on-change '(sort name)))")
   (slider (("label" "(value number)" "(min low)" "(max high)" "(step amount)" "(on-change make-message)" "properties ..."))
    "Adjust a bounded numeric value. Supply a positive step and an event constructor. Add on-preview for transient drag feedback."
    "A slider element."
    "(@ \"Volume\" (value gain) (min 0) (max 1) (step 0.05)\n  (on-change (fn [v] (list 'gain v))))")
   (progress-bar (("label" "(value fraction)" "properties ..."))
    "Display determinate progress with a finite fraction between 0 and 1."
    "A read-only progress element."
    "(@ \"Upload\" (value 0.6))")
   (choice (("label" "(value text)" "(expanded flag)" "(on-click message)" "properties ..."))
    "Display the selected string and expanded state. Handle the activation event to open your list of choices."
    "A choice element."
    "(@ \"Sort\" (value \"Name\") (expanded open?) (on-click '(choose)))")
   (text-area (("label" "(value text)" "(on-change make-message)" "properties ..."))
    "Edit multiple lines of text. The change procedure receives the proposed string and returns an event."
    "A multiline field element."
    "(@ \"Notes\" (value notes) (on-change (fn [s] (list 'edit s))))")
   (dialog (("base" "(content element-or-false)" "(on-dismiss message)" "properties ..."))
    "Show a centered dialog above the base. The panel and backdrop fade in place with the quick motion token. Pass #f as content when closed. Back and outside taps request dismissal. Keep the host mounted to restore focus."
    "A modal host element."
    "(@ page (content (and open? panel)) (on-dismiss '(close)))")
   (bottom-sheet (("base" "(content element-or-false)" "(on-dismiss message)" "properties ..."))
    "Show a bottom sheet above the base. Pass #f as content when closed. Back and outside taps request dismissal. Keep the host mounted to restore focus."
    "A modal host element."
    "(@ page (content (and open? panel)) (on-dismiss '(close)))")
   (drawer (("base" "(content element-or-false)" "(on-dismiss message)" "(side edge)" "properties ..."))
    "Show a left or right drawer above the base. Pass #f as content when closed. Back and outside taps request dismissal. Keep the host mounted to restore focus."
    "A modal host element."
    "(@ page (content (and open? panel)) (on-dismiss '(close)) (side :right))")
   (search-field (("label" "(value text)" "(on-change make-message)" "properties ..."))
    "Edit a search query. The built-in clear action proposes an empty string. Keep the event constructor pure."
    "A field with a clear action." "(@ \"Search\" (value query) (on-change edit))")
   (dropdown (("label" "(items pairs)" "(value key)" "(expanded flag)" "(on-toggle message)" "(on-change make-message)" "properties ..."))
    "Show a selected value with a scrollable list of options when expanded. Each option pairs a stable key with a label."
    "A dropdown element." "(@ \"Sort\" (items sorts) (value current) (expanded open?) (on-toggle '(toggle)) (on-change choose))")
   (date-picker (("label" "(value date)" "(on-change make-message)" "properties ..."))
    "Pick a civil date as (year month day). Set week-start from 0 (Sunday) to 6 (Saturday)."
    "A calendar element." "(@ \"Due\" (value '(2026 12 20)) (on-change choose) (week-start 1))")
   (time-picker (("label" "(value minutes)" "(on-change make-message)" "properties ..."))
    "Choose a time as 0 through 1439 minutes since midnight. Keep timezone conversion in the model."
    "A time picker element." "(@ \"Start\" (value 540) (on-change choose))")
   (each (("[item items]" "(key id)" "child"))
    "Build one child per list item inside a row, column or stack. A key is required. Use a stable, unique item ID so focus and animations follow items when reordered."
    "A list of keyed children, spliced into the parent." "(@ [task tasks] (key task.id)\n  (%text task.title))")))

(document! "syntax"
 '((def (("name" "value") ("name" "docstring" "value"))
    "Bind the result of an expression. An optional documentation string is available to `doc` and editor hover."
    "The named value." "(@ limit \"Page size.\" 20)")
   (defn (("name" "[args ...]" "body ...") ("name" "docstring" "[args ...]" "body ...") ("name" "case" "([args ...] body ...)" "...")
          ("name" "docstring" "case" "([args ...] body ...)" "..."))
    "Define a function. Parameters support patterns and a final `& rest`. Put an optional docstring after the name. Use `case` for multiple arities."
    "A procedure whose result is its last expression." "(@ double \"Double a number.\" [n] (* 2 n))")
   (fn (("[args ...]" "body ...") ("docstring" "[args ...]" "body ...")
        ("case" "([args ...] body ...)" "...") ("docstring" "case" "([args ...] body ...)" "..."))
    "Create an anonymous function. Parameters can destructure values. Use `case` for several arities. Binding it with `def` preserves its optional docstring."
    "A procedure that evaluates the body when called." "(map (@ [n] (* n n)) '(1 2 3))")
   (doc (("name"))
    "Read the documentation attached to a binding, including through an import or rename."
    "The docstring, or `#f` if absent." "(def answer \"The result.\" 42)\n(@ answer)")
   (defstruct (("Name" "{.field .optional default ...}"))
    "Define an immutable record. Start every field with a dot. Fields without defaults are required for Name-new. Read them with object.field."
    "A positional constructor, Name-new, Name-update, a predicate and immutable accessors."
    "(@ Task {.id .title .done? #f})\n(def task (Task-new {.title \"Read\" .id 1}))\n(Task-update task {.done? #t})")
   (match (("value" "(pattern => result) ..." "(else => fallback)"))
    "Test one value against ordered patterns. Write `pattern when test => result` for a guard. Use _ to discard, (or :a :b) for literal alternatives and (on :ok [value] => value) for a tagged list."
    "The last expression of the first matching clause with a true guard, or the final else."
    "(@ reply\n  (on :ok [n] when (positive? n) => n)\n  (else => 0))")
   (defview (("name" "[parameters ...]" "body ..."))
    "Define a component. Put required arguments before optional `[name default]` arguments. Return one element. A single unkeyed UI constructor as the body lets repeated calls in a row or column receive automatic keys. Forwarded elements retain their own keys."
    "A procedure that produces a UI element." "(@ title [task]\n  (ui/text task.title))")
   (defsignal (("name" "initial") ("name" "docstring" "initial"))
    "Create a writable signal once. Read its value with `@clicks` in .moi. Pass the cell itself to reactive/update! or reactive/set-value! in event handlers."
    "A named signal cell." "(@ clicks 0)\n(reactive/update! clicks add1)")
   (defcomputed (("name" "expression") ("name" "docstring" "expression"))
    "Delay an expression until its value is read. Track the cells it reads and cache the result until an input changes. In .moi, `@clicks` is short for `(reactive/get clicks)`."
    "A read-only computed cell." "(@ doubled (* 2 (reactive/get clicks)))")
   (defmemo (("name" "[parameters ...]" "body ...") ("name" "docstring" "[parameters ...]" "body ..."))
    "Define a memoized view. Use `[name default]` for trailing optional parameters. Arguments and reactive reads determine when the body runs. The default key is the name. Use `view/keyed` for repeated siblings."
    "A procedure that returns a deferred UI element." "(@ counter []\n  (ui/text (number->string (reactive/get clicks))))")
   (defevent (("name" "[model message]" "(on :tag [payload ...] => result)" "..." "(else => fallback)"))
    "Handle an event by tag and payload. The optional `when` guard runs after matching. Write `=>` before the body, :name for a literal and _ to ignore a value. Finish with `else` for unhandled events."
    "A procedure returning the next model, optionally with effects." "(@ update [count event]\n  (on :add [n]\n    when (positive? n)\n    => (+ count n))\n  (else => count))")
   (bind (("[pattern value ...]" "body ..."))
    "Bind names by matching list or vector patterns. Each input is evaluated once."
    "The result of the body." "(@ [(list x y) '(3 4)] (+ x y))")
   (if-let (("[pattern value]" "then" "else"))
    "Evaluate the value once. Bind the pattern only in the truthy branch."
    "The result of the selected branch." "(@ [task (find pending? tasks)] task.title \"Done\")")
   (when-let (("[pattern value]" "body ..."))
    "When the value is truthy, bind its pattern and evaluate the body."
    "The body's result when the value is truthy." "(@ [task (find pending? tasks)] (display task.title))")
   (-> (("value" "steps ..."))
    "Insert the preceding result as the first argument of each call."
    "The last result." "(@ 4 (+ 2) (* 3))")
   (->> (("value" "steps ..."))
    "Insert the preceding result as the last argument of each call."
    "The last result." "(@ tasks (filter pending?) (map task-title))")
   (as-> (("value" "name" "steps ..."))
    "Bind the previous result to the given name in each step. Place it anywhere in the expression."
    "The last result." "(@ 3 n (+ n n) (list n n))")))
