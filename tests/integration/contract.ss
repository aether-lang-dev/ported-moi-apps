;; Compare whole snapshots, independently of the docs-only api export.
(define baseline "api/2.0.0-alpha.1.scm")
(define copy (tmp "candidate.scm"))
(define original (replace (text baseline) "\r" ""))
(define (compare) (moi "tools" "api-manifest" "--source" copy))
(has (moi "tools" "api-manifest") "public contract rows")
(moi "tools" "api-manifest" "--output" copy)
(expect (text copy) => original)
(unchanged copy (lambda () (bad "Already exists" "tools" "api-manifest" "--output" copy)))
(has (compare) "Verified")
(has original "(library \"moi/view\" stable" "(library \"moi/diagnostics\" experimental"
  "(export \"moi\" \"run\" procedure (3 4)" "(export \"moi/ui\" \"text\" macro"
  "(record \"moi/layout\" \"x\" region read left)" "(event timer" "(effect procedure"
  "(cli switches" "(settings \"tools/cli/project.ss\" \"moi.json\"" "(editor-schema"
  "(control text " "(record \"moi/layout\" \"bounds\" region constructor" "(event window"
  "(native-abi 2" "(capability rendering" "(grammar reserved")
(lacks original "compatibility-only" "moi/container" "moi/ui/tree" "moi/playback" "moi/model"
  "(export \"moi\" \"define-model\"" "(export \"moi\" \"event-case\"" "(export \"moi\" \"run-app\""
  "(library \"moi/private/" "serial focus hover capture")
(for-each (lambda (edit)
  (ensure (not (equal? edit original)) "Fixture did not change")
  (save copy edit)
  (unchanged copy (lambda () (bad "API drift at row" "tools" "api-manifest" "--source" copy))))
  (list (cat original "(unexpected)\n")
        (substring original 0 (find-at original "(native-abi 2"))
        (replace original "(grammar reserved" "(grammar changed")
        (replace original "(native-abi 2" "(native-abi 3")
        (replace original "\"run\" procedure (3 4)" "\"run\" procedure (3)")))
