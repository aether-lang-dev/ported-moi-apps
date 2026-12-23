;what tools/aether.ss needs to know of examples/tally that its Scheme
;leaves to its values.
(source "examples/tally/main.moi")
(module "tally")
(title "Tally")
(types)
;A text file: the dialog up, the picker's timer finding no answer yet, the
;answer, a button that is off while the worker counts, and the counts. The
;report popped out. A CSV, which the second window follows. The report saved
;as text, as CSV and as PDF. Saving over the file counted, which is refused;
;the save dialog cancelled; and a place that is not there. Three CSV errors:
;a stray quote, one never closed, and Latin-1. A folder. The second window
;closed. Text that is not UTF-8, no text at all, a file that is not there,
;which leaves what was counted, and a CSV with nothing in it
(taps "open" "!picker" ">words.txt" "!picker" "table" "<file" "preview" "table" ">orders.csv" "!picker" "<table" "save" ">report.txt" "!picker" "<save" "csv" ">report.csv" "!picker" "<save" "pdf" ">report.pdf" "!picker" "<save" "csv" ">orders.csv" "!picker" "<save" "save" ">" "!picker" "save" ">nowhere/report.txt" "!picker" "<save" "table" ">stray.csv" "!picker" "<table" "table" ">open.csv" "!picker" "<table" "table" ">latin1.csv" "!picker" "<table" "browse" ">shelf" "!picker" "<folder" "preview" "open" ">broken.txt" "!picker" "<file" "open" ">empty.txt" "!picker" "<file" "open" ">missing.txt" "!picker" "<file" "table" ">headless.csv" "!picker" "<table" "csv" ">empty-report.csv" "!picker" "<save")
