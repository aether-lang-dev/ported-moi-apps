;what tools/aether.ss needs to know of examples/editor.moi that its Scheme
;leaves to its values.
(source "examples/editor.moi")
(module "editor")
(title "editor")
(types)
;More typed after the note, and Enter there, which is a new line; an email
;with no @, which is told so and has a button to empty it, and Enter, which
;the field then does not take; the @ typed, and Enter, which gives the
;keyboard up; typed again and emptied by its button, which leaves the
;keyboard in the field: a Tab back from there is the note, and Enter a line
;more; a number; a password, shown as dots, and BackSpace in it; Tab to the
;button and Enter, which resets; and Escape, which nothing takes
(taps "0=!" "0^enter" "1=ada" "1^enter" "1=@example.com" "1^enter" "1=x" "clear-email" "x^backtab" "x^enter" "2=42" "3=secret" "3^backspace" "x^tab" "x^enter" "1=a@b" "clear-email" "reset" "x^escape")
;more contrast and type half as large again, as a user may ask of the
;system: the High contrast theme, and the message under the email in lines
(from "fixtures-large" "1=ada" "scroll~-3" "3=pw" "1=@b" "clear-email" "reset")
;a narrow window: the message in three lines, and the page scrolled
(from "fixtures-narrow" "1=ada" "scroll~-2" "2=7" "scroll~1" "reset")
