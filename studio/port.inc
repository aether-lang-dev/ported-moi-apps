;what tools/aether.ss needs to know of examples/studio.moi that its Scheme
;leaves to its values.
(source "examples/studio.moi")
(module "studio")
(title "studio")
(types)
;A day picked; the month after, and two before, to a February; the page
;scrolled by the wheel; the hour and the minute set by a press on each
;slider, and by the keyboard; the rooms opened, Hall chosen, which says so
;with a button to undo it, and that pressed, and the timer that takes the
;word away; the rooms opened and shut, scrolled, and Stage chosen twice,
;which the second time has nothing to undo; the Rooms page, and Garden
;chosen there; a tap that the word over the button takes; the plan
;reviewed, and its sheet closed by Done, by a tap outside it and by Escape;
;the menu, Review from it, closed by its button and by a tap outside it;
;Reset, kept, and Reset again and taken. Then by the keyboard: Tab to Menu
;and Enter, Enter on what has the keyboard in the drawer, which is Review,
;Enter on Done, Tab on; Reset from the menu and Enter, which keeps the
;plan; and Escape with nothing open
(taps "2/3" "next" "previous" "previous" "schedule~-4" "hour@0.25" "minute@0.9" "x^left" "x^home" "schedule~-9" "trigger" "hall" "action" "!dismiss" "trigger" "trigger" "trigger" "options~-2" "stage" "!dismiss" "trigger" "options~-2" "stage" "nav/rooms" "rooms/garden" "form/review" "!dismiss" "nav/rooms" "nav/schedule" "schedule~-9" "form/review" "summary/close" "form/review" "scrim@0.5:0.1" "form/review" "x^escape" "schedule~9" "menu" "items/review" "summary/close" "menu" "items/close" "menu" "scrim@0.95:0.5" "menu" "items/reset" "cancel" "menu" "items/reset" "actions/reset" "x^tab" "x^enter" "x^enter" "x^enter" "x^tab" "x^tab" "x^enter" "menu" "items/reset" "x^enter" "x^escape" "!dismiss")
;a wide window: the calendar and the times side by side, the rooms four
;across, and nothing to scroll
(from "fixtures-wide" "3/4" "previous" "hour@0.5" "minute^end" "trigger" "hall" "action" "nav/rooms" "rooms/stage" "!dismiss" "menu" "items/review" "summary/close" "menu" "items/reset" "actions/reset")
;a small one: the menu as wide as it has room for, the rooms scrolled
(from "fixtures-small" "menu" "items/close" "schedule~-20" "form/review" "summary/close" "nav/rooms" "rooms~-3" "rooms/stage" "menu" "items/reset" "scrim@0.5:0.02")
