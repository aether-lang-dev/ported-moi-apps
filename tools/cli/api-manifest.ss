;; Freeze the public contract independently of prose, machine paths or caches.
(define baseline "api/2.0.0-alpha.1.scm")
(define (generate-contract)
  (define out (open-output-string))
  (define (emit . row) (write row out) (newline out))
  (define (visit source x)
    (when (pair? x)
      (cond
        [(and (eq? (car x) 'validate-keys) (symbol? (cadr x)) (= (length x) 4))
         (emit 'settings source (cond [(string? (cadddr x)) (cadddr x)]
                 [(equal? source "tools/cli/project.ss") "moi.json"]
                 [else (cadr x)]) (caddr x))]
        [(and (eq? (car x) 'keys) (equal? source "tools/editor/metadata.ss")
              (= (length x) 3) (pair? (caddr x)))
         (emit 'editor-schema (cadr x) (caddr x))]
        [(and (eq? (car x) 'define) (eq? (cadr x) 'forbidden))
         (emit 'grammar 'reserved (caddr x))]
        [(not (memq (car x) '(quote quasiquote syntax quasisyntax)))
         (let loop ([xs x])
           (when (pair? xs) (visit source (car xs)) (loop (cdr xs))))])))
  (define (validators source)
    (call-with-input-file source
      (lambda (p)
        (let loop ()
          (let ([x (read p)])
            (unless (eof-object? x) (visit source x) (loop)))))))
  (define (header file)
    (for-each (lambda (line)
      (let ([s (trim line)])
        (unless (or (starts? s "//") (equal? s "")) (emit 'native file s))))
      (lines (path "platforms/shared/include" file))))
  (emit 'manifest 1 'baseline "2.0.0-alpha.1")
  (display (replace (capture scheme "--libdirs" "scheme" "--script" "tools/editor.ss" "manifest") "\r" "") out)
  (for-each validators
    '("tools/cli/project.ss" "tools/cli/flavors.ss" "tools/cli/libraries.ss"
      "tools/cli/plugins.ss" "tools/cli/android-plugins.ss" "tools/cli/registry.ss"
      "tools/editor/metadata.ss" "scheme/moi/private/language.sls"))
  (emit 'settings 'flavor flavor-fields)
  (emit 'registry 'read '(1 2) 'published 2)
  (emit 'cli 'commands commands)
  (emit 'cli 'switches flags)
  (emit 'cli 'options values-needed)
  (emit 'targets platforms)
  (emit 'capabilities capabilities:platforms)
  (for-each (lambda (name)
    (emit 'capability name (map (lambda (os) (capabilities:status name os)) capabilities:platforms)))
    (capabilities:names))
  (for-each header '("moi_plugin.h" "moi_playback.h"))
  ;; Behavioral promises have explicit rows and executable companion tests.
  (for-each (lambda (row) (apply emit row))
    '((grammar import "library/path[:alias]" "(open library/path)")
      (grammar definitions def defn defstruct defevent defview defsignal defcomputed defmemo)
      (grammar fields "{.required .optional default}" "Type-new" "Type-update" "object.field")
      (grammar event "(on :tag [pattern ...] [when guard] => body ...)" "(else => body ...)")
      (grammar bindings "(let [name value ...] body ...)" parallel let* sequential)
      (grammar cond "(when test => body ...)" "(else => body ...)")
      (grammar match "(pattern => body ...)" "(on :tag [pattern ...] => body ...)")
      (grammar constructors "(Type-new {.field value ...})" "(Type-update record {.field value ...})")
      (grammar access "record.field" "@signal")
      (event lifecycle (start) (pause) (resume) (stop))
      (event input (tap x y) (system-changed))
      (event timer (timer key active-seconds))
      (event activation (open-file path) (open-url url))
      (event window (window id kind a b) (drop window-id kind data))
      (event menu (menu bar id) (menu context id-or-cancelled) (menu tray id))
      (event media (media command value) (media tick #f))
      (effect update (model event) (next-model) (next-model ordered-effects))
      (effect procedure (send!) after-model-commit)
      (effect timer after every cancel)
      (native-abi 2 (moi.playback 1) (moi.playback.host 1) (moi.metadata 1))))
  (get-output-string out))
(define (check-contract file actual)
  (define old (lines file))
  (define new (filter nonempty? (split actual "\n")))
  (let loop ([before old] [after new] [n 1])
    (cond
      [(and (null? before) (null? after)) (printf "Verified ~a public contract rows against ~a\n" (- n 1) file)]
      [(or (null? before) (null? after) (not (equal? (car before) (car after))))
       (fail "API drift at row ~a in ~a\nExpected ~a\nObserved ~a\nReview the change with moi tools api-manifest --output FILE and diff the snapshots."
         n file (if (pair? before) (car before) "<end>") (if (pair? after) (car after) "<end>"))]
      [else (loop (cdr before) (cdr after) (+ n 1))])))
(ensure (not (and output (option 'source))) "Choose either --source or --output")
(if output
    (begin
      (ensure (not (file-exists? output)) "Already exists: ~a" output)
      (save output (generate-contract)))
    (check-contract (if (option 'source) (absolute (option 'source)) baseline) (generate-contract)))
