;what tools/aether.ss needs to know of examples/hello.moi that its Scheme
;leaves to its values. Its model is the library beside it, examples/demo/model.moi.
(source "examples/hello.moi")
(module "hello")
(title "Hello")
(types)
;The theme round its three, Day, High contrast and Night again; the robot
;tapped, the timer that lets it down, two taps more and the timer; the robot
;dragged up to the right and held there, and let go; dragged down to the
;left, past as far as it goes, held and let go; dragged and let go at once;
;pressed for a second, which is no tap; the battery's timer; Day, and a tap in
;it; Motion, the sample's timer twice with no accelerometer to read, a tap on
;what Motion shows, which does nothing, High contrast there, the battery's
;timer again; Hello, and the sample's timer that is no longer set; then by
;the keyboard: Tab to Hello, to Motion and to the theme's button, Enter there
;(Night); back a Tab and Enter (Motion), the sample's timer, back a Tab and
;Enter (Hello), the timer that is gone; three Tabs round to the robot and
;Enter, a tap, and its timer; and Escape, which nothing takes
(taps "theme" "theme" "theme" "greeting" "!settle" "greeting" "greeting" "!settle" "greeting%30:-20:down" "%up" "greeting%-80:60:down" "%up" "greeting%10:10" "greeting%hold" "!settle" "!battery" "theme" "greeting" "!settle" "motion" "!sample" "!sample" "readings" "theme" "!battery" "hello" "!sample" "greeting" "x^tab" "x^tab" "x^tab" "x^enter" "x^backtab" "x^enter" "!sample" "x^backtab" "x^enter" "!sample" "x^tab" "x^tab" "x^tab" "x^enter" "!settle" "x^escape")
