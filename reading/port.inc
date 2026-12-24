;what tools/aether.ss needs to know of examples/reading.moi that its Scheme
;leaves to its values.
(source "examples/reading.moi")
(module "reading")
(title "reading")
(types)
;Dark theme on, and Keep screen awake; a page added; the slider pressed a
;quarter of the way along, then sent to its end by the End key: the goal,
;where the button takes nothing more; pressed half way and back ten by
;PageDown; to the end and one back by the arrow, and the button to the goal;
;the unit changed to minutes, a minute added by the button and one by Enter
;on it; back to pages and to minutes again by the arrow keys; both switches off
(taps "theme" "awake" "more" "read@0.25" "read^end" "more" "read@0.5" "read^page-down" "read^end" "read^left" "more" "minutes" "more" "more^enter" "minutes" "minutes^left" "pages^down" "awake" "theme")
