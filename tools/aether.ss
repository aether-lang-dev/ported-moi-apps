;; tools/aether.ss -- moi apps to Aether, on ports/aether's moi_ui.ae.
;;
;;   scheme --script tools/aether.ss ports/aether/<app>   write <app>/<module>.ae
;;   scheme --script tools/aether.ss --theme              write ports/aether/moi_theme.ae
;;   scheme --script tools/aether.ss --oracle ports/aether/<app> W H [key ...]
;;                                  moi's own view, laid out, after a tap on each key
;;
;; It runs in moi's own Chez, with moi's libraries loaded, and leans on them:
;; moi's reader and brace grouping read the app; moi's own macros expand each
;; body, so `ui/` properties, automatic keys, `@cell` reads and `:literals`
;; arrive here as plain calls of moi/view/tree's constructors; the API
;; manifest (api/2.0.0.scm) says which of a constructor's arguments are
;; elements; the theme's values are read out of (moi theme). What is left for
;; this file is the shape of the Aether.
;;
;; A form it can not say is written as a comment, `// untranslated: ...`,
;; and port.sh stops on it.
;;
;; Copyright (c) 2026 Paul Hammant. MIT: see LICENSE at the root of this tree.
(import (chezscheme))
(define root (path-parent (path-parent (car (command-line)))))
(when (string=? root "") (set! root "."))
(current-directory root)
(library-directories '("scheme"))
(include "scheme/moi/private/vocabulary.ss")
(import (moi private braces))

(define (fail . xs) (display "aether: " (current-error-port))
  (for-each (lambda (x) (display x (current-error-port))) xs) (newline (current-error-port)) (exit 1))

;; ---- reading, as moi reads ----

(define (strip x)
  (cond [(annotation? x) (strip (annotation-expression x))]
        [(pair? x) (cons (strip (car x)) (strip (cdr x)))]
        [else x]))
(define (read-moi path)
  (let* ([b (open-file-input-port path)] [sfd (make-source-file-descriptor path b #t)]
         [text (call-with-port (transcoded-port b (native-transcoder)) get-string-all)]
         [p (open-string-input-port text)])
    (let loop ([fp 0] [acc '()])
      (let-values ([(x next) (get-datum/annotations p sfd fp)])
        (if (eof-object? x) (reverse acc)
            (loop next (cons (strip (application-form x text)) acc)))))))
(define (read-all path) (call-with-input-file path (lambda (p) (let loop ([acc '()]) (let ([x (read p)]) (if (eof-object? x) (reverse acc) (loop (cons x acc))))))))

;; ---- expanding, as moi expands ----

(define env #f)
(define (make-env! source imports)
  (set! env (copy-environment (scheme-environment)))
  (eval `(import ,@application-prelude ,@(application-imports source imports)) env))

;; What Chez's expander leaves, made plain: a library's export is (lib name),
;; an app's own top-level name and a primitive are their symbols, a local is
;; its name, and the wrapper that loads the libraries is dropped.
(define (name-of s) (string->symbol (symbol->string s)))
(define (prim? x) (and (pair? x) (eq? (car x) '$primitive)))
(define (plain x)
  (cond
    [(symbol? x) (name-of x)]
    [(not (pair? x)) x]
    [(eq? (car x) 'quote) (list 'quote (let q ([d (cadr x)]) (cond [(symbol? d) (name-of d)] [(pair? d) (cons (q (car d)) (q (cdr d)))] [else d])))]
    [(prim? x) (caddr x)]
    [(and (prim? (car x)) (eq? (caddr (car x)) '$top-level-value))
     (let ([n (name-of (cadr (cadr x)))]) (if (= 3 (cadr (car x))) (list 'lib n) n))]
    [(and (eq? (car x) 'begin) (pair? (cdr x)) (pair? (cadr x)) (prim? (car (cadr x)))
          (eq? (caddr (car (cadr x))) '$invoke-library))
     (plain (cons 'begin (cddr x)))]
    [(and (eq? (car x) 'begin) (pair? (cdr x)) (null? (cddr x))) (plain (cadr x))]
    [else (map plain x)]))
;; A body, with the names in scope around it
(define (expand-body params body)
  (let ([x (plain (expand `(lambda ,params (moi-form ,body ())) env))])
    (unless (and (pair? x) (eq? (car x) 'lambda)) (fail "unexpected expansion: " x))
    (let ([b (cddr x)]) (if (null? (cdr b)) (car b) (cons 'begin b)))))

;; ---- the manifest: which arguments of a constructor are elements ----

(define ctors (make-hashtable symbol-hash eq?))
(define (load-manifest!)
  (for-each
    (lambda (row)
      (when (and (pair? row) (eq? (car row) 'export) (string=? (cadr row) "moi/view/tree")
                 (eq? (cadddr row) 'procedure) (pair? (list-ref row 5)))
        (hashtable-set! ctors (string->symbol (caddr row)) (car (list-ref row 5)))))
    (read-all "api/2.0.0.scm")))
(define (element-role? r) (member r '("child" "children ..." "el" "element")))

;; ---- names and types ----

(define (snake s)
  (list->string (map (lambda (c) (if (memv c '(#\- #\/ #\#)) #\_ c)) (string->list (if (symbol? s) (symbol->string s) s)))))
(define types (make-hashtable symbol-hash eq?))      ; name -> Aether type
(define kinds (make-hashtable symbol-hash eq?))      ; name -> signal | computed | view | fn
(define (type-of x locals)
  (cond
    [(and (integer? x) (exact? x)) "int"] [(number? x) "float"] [(string? x) "string"] [(boolean? x) "bool"]
    [(symbol? x) (cond [(assq x locals) => cdr] [(hashtable-ref types x #f)] [else (fail "no type for " x ": say it in port.inc")])]
    [(pair? x)
     (case (car x)
       [(format string-append number->string) "string"]
       [(+ - * add1 sub1 max min) (type-of (cadr x) locals)]
       [(= < > <= >= not eq? equal?) "bool"]
       [(if) (type-of (caddr x) locals)]
       [else (cond [(and (pair? (car x)) (eq? (caar x) 'lib) (eq? (cadar x) 'get)) (type-of (cadr x) locals)]
                   [(symbol? (car x)) (or (hashtable-ref types (car x) #f) (fail "no type for what " (car x) " gives"))]
                   [else (fail "no type for " x)])])]
    [else (fail "no type for " x)]))

;; ---- expressions ----

(define (str s) (let ([o (open-output-string)]) (write s o) (get-output-string o)))
(define (join xs sep) (if (null? xs) "" (fold-left (lambda (a b) (string-append a sep b)) (car xs) (cdr xs))))
;; (format "Count  ~a" count) is "Count  ${count}"
(define (interpolate template args locals)
  (let loop ([cs (string->list template)] [args args] [acc '()])
    (cond
      [(null? cs) (string-append "\"" (apply string-append (reverse acc)) "\"")]
      [(and (char=? (car cs) #\~) (pair? (cdr cs)) (memv (cadr cs) '(#\a #\s)) (pair? args))
       (loop (cddr cs) (cdr args) (cons (string-append "${" (expr (car args) locals) "}") acc))]
      [(memv (car cs) '(#\" #\\ #\$)) (loop (cdr cs) args (cons (string #\\ (car cs)) acc))]
      [else (loop (cdr cs) args (cons (string (car cs)) acc))])))
(define infix '((+ . "+") (- . "-") (* . "*") (= . "==") (< . "<") (> . ">") (<= . "<=") (>= . ">=")))
(define (expr x locals)
  (cond
    [(string? x) (str x)]
    [(boolean? x) (if x "true" "false")]
    [(number? x) (number->string x)]
    [(symbol? x)
     (case (hashtable-ref kinds x #f)
       [(computed) (string-append (snake x) "()")]
       [else (snake x)])]
    [(and (pair? x) (eq? (car x) 'quote) (symbol? (cadr x))) (str (symbol->string (cadr x)))]
    [(and (pair? x) (eq? (car x) 'format) (string? (cadr x))) (interpolate (cadr x) (cddr x) locals)]
    [(and (pair? x) (assq (car x) infix) (= 3 (length x)))
     (string-append (expr (cadr x) locals) " " (cdr (assq (car x) infix)) " " (expr (caddr x) locals))]
    [(and (pair? x) (eq? (car x) 'add1)) (string-append (expr (cadr x) locals) " + 1")]
    [(and (pair? x) (eq? (car x) 'sub1)) (string-append (expr (cadr x) locals) " - 1")]
    [(and (pair? x) (eq? (car x) 'not)) (string-append "!(" (expr (cadr x) locals) ")")]
    [(and (pair? x) (eq? (car x) 'if) (= 4 (length x)))
     (string-append "if " (expr (cadr x) locals) " { " (expr (caddr x) locals) " } else { " (expr (cadddr x) locals) " }")]
    ;; (reactive/get cell): a signal is its var, a computed value its function
    [(and (pair? x) (equal? (car x) '(lib get))) (expr (cadr x) locals)]
    [(and (pair? x) (symbol? (car x)) (hashtable-ref kinds (car x) #f))
     (string-append (snake (car x)) "(" (join (map (lambda (a) (expr a locals)) (cdr x)) ", ") ")")]
    [else (string-append "/* untranslated: " (str x) " */")]))

;; ---- statements ----

(define out #f)
(define (line depth . xs)
  (display (make-string (* 4 depth) #\space) out) (for-each (lambda (x) (display x out)) xs) (newline out))
(define (untranslated depth x) (line depth "// untranslated: " (str x)))

;; A message, '(increment): its tag. One with more than a tag waits for the
;; first app that sends one.
(define (message-tag x)
  (and (pair? x) (eq? (car x) 'quote) (pair? (cadr x)) (null? (cdr (cadr x))) (symbol? (car (cadr x)))
       (symbol->string (car (cadr x)))))
(define (float x) (if (and (number? x) (exact? x)) (string-append (number->string x) ".0") (number->string x)))
;; An argument of a constructor, by what the manifest calls it
(define (argument role x locals)
  (cond
    [(string=? role "key") (if (and (pair? x) (eq? (car x) 'quote)) (str (symbol->string (cadr x))) (expr x locals))]
    [(member role '("gap" "padding"))
     (cond [(number? x) (float x)]
           [(and (pair? x) (eq? (car x) 'quote)) (string-append "space(" (str (symbol->string (cadr x))) ")")]
           [else (expr x locals)])]
    [(string=? role "message") (let ([t (message-tag x)]) (if t (str t) (string-append "/* untranslated: " (str x) " */")))]
    [else (expr x locals)]))
(define known '(inset column spacer label button))   ; moi_ui.ae's words so far
;; An element: a constructor's call with its children in its block, or a
;; view of the app's own
(define (element depth x locals)
  (cond
    [(and (pair? x) (pair? (car x)) (eq? (caar x) 'lib) (hashtable-ref ctors (cadar x) #f))
     => (lambda (roles)
          (let loop ([roles roles] [args (cdr x)] [vals '()] [kids '()])
            (cond
              [(null? args)
               (if (memq (cadar x) known)
                   (let ([call (string-append (snake (cadar x)) "(" (join (reverse vals) ", ") ")")])
                     (if (null? kids) (line depth call)
                         (begin (line depth call " {")
                                (for-each (lambda (k) (element (+ depth 1) k locals)) (reverse kids))
                                (line depth "}"))))
                   (untranslated depth x))]
              [(null? roles) (untranslated depth x)]
              [(string=? (car roles) "children ...") (loop roles (cdr args) vals (cons (car args) kids))]
              [(element-role? (car roles)) (loop (cdr roles) (cdr args) vals (cons (car args) kids))]
              [else (loop (cdr roles) (cdr args) (cons (argument (car roles) (car args) locals) vals) kids)])))]
    [(and (pair? x) (symbol? (car x)) (memq (hashtable-ref kinds (car x) #f) '(view)))
     (line depth (expr x locals))]
    [(and (pair? x) (eq? (car x) 'if) (equal? (cdddr x) '((void))))
     (line depth "if " (expr (cadr x) locals) " {") (element (+ depth 1) (caddr x) locals) (line depth "}")]
    [else (untranslated depth x)]))

;; What an update's arm does before its result
(define (effect depth x locals)
  (cond
    ;; (reactive/update! signal f)
    [(and (pair? x) (equal? (car x) '(lib update!)) (symbol? (cadr x)) (memq (caddr x) '(add1 sub1)))
     (line depth (snake (cadr x)) " = " (expr (list (caddr x) (cadr x)) locals))]
    [(and (pair? x) (equal? (car x) '(lib set-value!)) (symbol? (cadr x)))
     (line depth (snake (cadr x)) " = " (expr (caddr x) locals))]
    [else (untranslated depth x)]))
(define (result depth body locals)
  (let ([xs (if (and (pair? body) (eq? (car body) 'begin)) (cdr body) (list body))])
    (let loop ([xs xs])
      (if (null? (cdr xs)) (line depth "return " (expr (car xs) locals))
          (begin (effect depth (car xs) locals) (loop (cdr xs)))))))

;; ---- top-level forms ----

(define (params-text params locals)
  (join (map (lambda (p) (string-append (snake p) ": " (cdr (assq p locals)))) params) ", "))
(define (emit-form x)
  (define head (and (pair? x) (car x)))
  (case head
    [(import view/run) (void)]
    [(defsignal)
     (line 0 "var " (snake (cadr x)) " = " (expr (caddr x) '())) (newline out)]
    [(defcomputed)
     (let ([body (expand-body '() (caddr x))])
       (line 0 (snake (cadr x)) "() -> " (hashtable-ref types (cadr x) #f) " { return " (expr body '()) " }") (newline out))]
    [(defview defmemo)
     (let* ([params (caddr x)] [locals (map (lambda (p) (cons p (hashtable-ref types p #f))) params)]
            [body (expand-body params (cons 'begin (cdddr x)))]
            ;; a memoized view's element is keyed by the view's name
            [body (if (and (eq? head 'defmemo) (pair? body) (pair? (car body)) (eq? (caar body) 'lib)
                           (pair? (cdr body)) (pair? (cadr body)) (eq? (car (cadr body)) 'quote))
                      (cons (car body) (cons (list 'quote (cadr x)) (cddr body)))
                      body)])
       (line 0 (snake (cadr x)) "(" (params-text params locals) ") {")
       (element 1 body locals)
       (line 0 "}") (newline out))]
    [(defevent)
     (let* ([state (car (caddr x))] [event (cadr (caddr x))]
            [st (hashtable-ref types state #f)] [locals (list (cons state st) (cons event "Msg"))])
       (line 0 (snake (cadr x)) "(" (snake state) ": " st ", " (snake event) ": Msg) -> " st " {")
       (for-each
         (lambda (arm)
           (define (rest-after-arrow xs) (cdr (memq '=> xs)))
           (cond
             [(and (eq? (car arm) 'on) (pair? (cadr arm)) (null? (cdr (cadr arm))) (eq? (caddr arm) '=>))
              (line 1 "if " (snake event) ".tag == " (str (symbol->string (car (cadr arm)))) " {")
              (result 2 (expand-body (list state event) (cons 'begin (rest-after-arrow arm))) locals)
              (line 1 "}")]
             [(eq? (car arm) 'else)
              (result 1 (expand-body (list state event) (cons 'begin (rest-after-arrow arm))) locals)]
             [else (untranslated 1 arm)]))
         (cdddr x))
       (line 0 "}") (newline out))]
    [else (untranslated 0 x) (newline out)]))

;; What each name is, and its type, before anything is written: the model's
;; type is its first value's, and update's state and the view's argument
;; are the model.
(define (survey! forms config)
  (for-each (lambda (pair) (hashtable-set! types (car pair) (cadr pair))) (cond [(assq 'types config) => cdr] [else '()]))
  (let ([run (or (find (lambda (x) (and (pair? x) (eq? (car x) 'view/run))) forms) (fail "no (view/run ...)"))])
    (for-each
      (lambda (x)
        (case (and (pair? x) (car x))
          [(defsignal) (hashtable-set! kinds (cadr x) 'signal) (hashtable-set! types (cadr x) (type-of (caddr x) '()))]
          [(defcomputed) (hashtable-set! kinds (cadr x) 'computed)]
          [(defview defmemo) (hashtable-set! kinds (cadr x) 'view)]
          [(defevent) (hashtable-set! kinds (cadr x) 'fn)]))
      forms)
    (let ([model (type-of (cadr run) '())])
      (define (find-def name) (find (lambda (x) (and (pair? x) (memq (car x) '(defevent defview defmemo)) (eq? (cadr x) name))) forms))
      (hashtable-set! types (car (caddr (find-def (caddr run)))) model)
      (hashtable-set! types (caddr run) model)
      (let ([view (find-def (cadddr run))])
        (unless (= 1 (length (caddr view))) (fail "the view takes the model"))
        (hashtable-set! types (car (caddr view)) model)))
    ;; a computed value's type is its expression's, once the signals are known
    (for-each
      (lambda (x)
        (when (and (pair? x) (eq? (car x) 'defcomputed))
          (hashtable-set! types (cadr x) (type-of (expand-body '() (caddr x)) '()))))
      forms)
    run))

(define (git . args)
  (let-values ([(to from err pid) (open-process-ports (string-append "git " (join args " ")) 'line (native-transcoder))])
    (let ([s (get-line from)]) (if (eof-object? s) "" s))))

(define (translate dir)
  (let* ([config (read-all (string-append dir "/port.inc"))]
         [get (lambda (k) (cond [(assq k config) => cadr] [else (fail dir "/port.inc has no " k)]))]
         [source (get 'source)] [module (get 'module)]
         [forms (read-moi source)])
    (unless (and (pair? forms) (pair? (car forms)) (eq? (caar forms) 'import)) (fail source ": no import header"))
    (load-manifest!)
    (make-env! source (cdar forms))
    (let ([run (survey! forms config)] [path (string-append dir "/" module ".ae")])
      (set! out (open-file-output-port path (file-options no-fail) 'block (native-transcoder)))
      (line 0 "// " source ", in Aether with aether-ui.")
      (line 0 "// Generated by tools/aether.ss from moi, then ports/aether's fixups.")
      (line 0 "// Do not edit: change the translator, port.inc or fixups.patch, and run")
      (line 0 "// ports/aether/port.sh again.")
      (line 0 "// From moi " (git "rev-parse --short main") ".")
      (line 0 "//")
      (line 0 "// Copyright (c) 2026 Mohammadreza Hajianpour.")
      (line 0 "// MIT, as moi is: see LICENSE at the root of this tree.")
      (newline out)
      (line 0 "import moi_ui (*)")
      (line 0 "import moi_theme (space)")
      (line 0 "import std.os (os_getenv)")
      (newline out)
      (line 0 "struct Msg { tag: string }")
      (newline out)
      (line 0 "var model = " (expr (cadr run) '()))
      (newline out)
      (for-each emit-form (cdr forms))
      (line 0 "main() {")
      (line 1 "on_view() callback { " (snake (cadddr run)) "(model) }")
      (line 1 "on_message() callback |tag: string| { model = " (snake (caddr run)) "(model, Msg { tag: tag }) }")
      (line 1 "taps = os_getenv(\"MOI_DUMP\")")
      (line 1 "if taps != null { dump(360, 640, taps) } else { run(" (str (get 'title)) ") }")
      (line 0 "}")
      (close-port out)
      (display (string-append "aether: wrote " path "\n")))))

;; ---- the theme, read out of moi ----

(define (theme!)
  (let ([e (copy-environment (scheme-environment))])
    (eval '(import (prefix (moi theme) t:)) e)
    (let ([night (eval 't:night e)]
          [path "ports/aether/moi_theme.ae"])
      (define (value group key) (eval `(,group ',night ',key) e))
      (set! out (open-file-output-port path (file-options no-fail) 'block (native-transcoder)))
      (line 0 "// moi's Night theme (scheme/moi/theme.sls), its values read out of moi.")
      (line 0 "// Generated by tools/aether.ss --theme. Do not edit.")
      (line 0 "//")
      (line 0 "// Copyright (c) 2026 Mohammadreza Hajianpour.")
      (line 0 "// MIT, as moi is: see LICENSE at the root of this tree.")
      (newline out)
      (line 0 "exports ( space, type_size, radius, color )")
      (for-each
        (lambda (spec)
          (newline out)
          (line 0 (car spec) "(k: string) -> " (cadr spec) " {")
          (for-each (lambda (k)
                      (let ([v (value (caddr spec) k)])
                        (line 1 "if k == " (str (symbol->string k)) " { return "
                              (if (string=? (cadr spec) "float") (float v) (string-append "0x" (number->string v 16))) " }")))
                    (cadddr spec))
          (line 1 "return " (if (string=? (cadr spec) "float") "0.0" "0"))
          (line 0 "}"))
        '(("space" "float" t:space (indicator xs sm md lg xl control field ring))
          ("type_size" "float" t:type-size (caption body control title display))
          ("radius" "float" t:radius (mark control panel pill))
          ("color" "long" t:color (background surface control hover pressed text muted accent accent-hover
                                   accent-pressed on-accent focus outline info danger))))
      (close-port out)
      (display (string-append "aether: wrote " path "\n")))))

;; ---- moi's own view, laid out: what the port's dump is held to ----

(define (oracle dir w h taps)
  (let* ([config (read-all (string-append dir "/port.inc"))]
         [source (cadr (assq 'source config))]
         [forms (read-moi source)]
         [run (find (lambda (x) (and (pair? x) (eq? (car x) 'view/run))) forms)]
         [e (copy-environment (scheme-environment))])
    (eval `(import ,@application-prelude ,@(application-imports source (cdar forms))
                   (prefix (moi test screen) screen:) (prefix (moi view tree) tree:) (prefix (moi layout) l:)) e)
    ;; the app's definitions, without its (view/run ...)
    (for-each (lambda (x) (unless (eq? x run) (eval `(moi-form ,x ()) e))) (cdr forms))
    ;; each tap is his: the button's message, to his update, and his view
    ;; of the model it gives
    (let* ([model (eval (cadr run) e)]
           [show (lambda (m) (eval `(,(cadddr run) ',m) e))]
           [page (eval `(screen:mount ',(show model) ,w ,h) e)]
           [nodes (begin
                    (for-each
                      (lambda (key)
                        ;; an automatic key is a symbol of moi's own making: found by how it prints
                        (let* ([n (or (find (lambda (n) (string=? key (format "~a" ((eval 'tree:node-key e) n))))
                                            ((eval 'tree:nodes e) page))
                                      (fail "no element keyed " key))]
                               [event (eval `(screen:tap! ',page ',((eval 'tree:node-key e) n)) e)])
                          (set! model (eval `(,(caddr run) ',model ',event) e))
                          (eval `(screen:render! ',page ',(show model) ,w ,h) e)))
                      taps)
                    ((eval 'tree:nodes e) page))])
      (for-each
        (lambda (n)
          (let* ([b ((eval 'tree:node-bounds e) n)] [name ((eval 'tree:node-name e) n)])
            (define (num v) (let ([v (inexact v)]) (if (= v (round v)) (number->string (exact (round v))) (number->string v))))
            (display (join (list (format "~a" ((eval 'tree:node-key e) n))
                                 (format "~a" ((eval 'tree:node-role e) n))
                                 (num ((eval 'l:x e) b)) (num ((eval 'l:y e) b))
                                 (num ((eval 'l:width e) b)) (num ((eval 'l:height e) b))
                                 (if (string? name) name "")) " "))
            (newline)))
        nodes))))

(let ([args (cdr (command-line))])
  (cond
    [(equal? args '("--theme")) (theme!)]
    [(and (>= (length args) 4) (string=? (car args) "--oracle"))
     (oracle (cadr args) (string->number (caddr args)) (string->number (cadddr args))
             (cddddr args))]
    [(= 1 (length args)) (translate (car args))]
    [else (fail "usage: tools/aether.ss ports/aether/<app> | --theme | --oracle ports/aether/<app> W H [key ...]")]))
