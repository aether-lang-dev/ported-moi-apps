;; tools/aether.ss -- moi apps to Aether, on ports/aether's moi_ui.ae.
;;
;;   scheme --script tools/aether.ss ports/aether/<app>   write <app>/<module>.ae
;;   scheme --script tools/aether.ss --forms ports/aether/<app>   the same, and each body as it is given to say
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
(include "tools/language.ss")
(import (moi private braces))

(define soft #f)   ; when set, a failure gives #f to it and the translator goes on
(define (try thunk) (call/cc (lambda (k) (fluid-let ([soft k]) (thunk)))))
(define (fail . xs) (when soft (soft #f)) (display "aether: " (current-error-port))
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
(define gens (make-hashtable symbol-hash eq?))       ; a generated name as written -> the symbol itself
(define (name-of s)
  (let ([n (string->symbol (symbol->string s))])
    (when (or (gensym? s) (uninterned-symbol? s)) (hashtable-set! gens n s))
    n))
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

;; ---- the manifest: which arguments of a constructor are elements ----

(define ctors (make-hashtable symbol-hash eq?))      ; name -> its argument lists, by what each is called
(define (load-manifest!)
  (for-each
    (lambda (row)
      (when (and (pair? row) (eq? (car row) 'export) (member (cadr row) '("moi/view/tree" "moi/controls"))
                 (eq? (cadddr row) 'procedure) (pair? (list-ref row 5))
                 (or (string=? (cadr row) "moi/view/tree") (not (hashtable-ref ctors (string->symbol (caddr row)) #f))))
        (hashtable-set! ctors (string->symbol (caddr row)) (list-ref row 5))))
    (read-all "api/2.0.0.scm")))
(define (element-role? r) (member r '("child" "children ..." "el" "element" "content" "viewport")))
;; The argument list a call of n arguments is of
(define (roles-for name n)
  (let ([all (hashtable-ref ctors name #f)])
    (and all
         (or (find (lambda (roles) (= (length roles) n)) all)
             (find (lambda (roles) (and (pair? roles) (string=? (car (last-pair roles)) "children ...")
                                        (>= n (- (length roles) 1)))) all)))))

;; ---- what the app defines ----

(define (snake s)
  (list->string
    (filter (lambda (c) (not (memv c '(#\? #\!))))
            (map (lambda (c) (if (memv c '(#\- #\/ #\# #\>)) #\_ c)) (string->list (if (symbol? s) (symbol->string s) s))))))
(define types (make-hashtable symbol-hash eq?))      ; a name's Aether type; a function's is what it gives
(define kinds (make-hashtable symbol-hash eq?))      ; signal | computed | view | fn | def | inline | struct
(define params-of (make-hashtable symbol-hash eq?))  ; a function's parameters
(define bodies (make-hashtable symbol-hash eq?))     ; a function's body, simplified
(define param-types (make-hashtable symbol-hash eq?)); a function's parameters' types, once a call has said
(define structs (make-hashtable symbol-hash eq?))    ; a struct's fields: (name . type or #f) ...
(define accessors (make-hashtable symbol-hash eq?))  ; Task-id -> id
(define tags (make-hashtable symbol-hash eq?))       ; a message's tag -> the types of what it carries
(define (elem t) (let ([n (string-length t)]) (if (and (> n 2) (string=? (substring t (- n 2) n) "[]")) (substring t 0 (- n 2)) (fail "not a list's type: " t))))

;; ---- the expansion, made what the app said: fields, records and the
;; app's own higher-order functions written out ----

(define show-forms #f)
(define counter 0)
(define (fresh base) (set! counter (+ counter 1)) (string->symbol (format "~a_~a" base counter)))
(define (free x)
  (cond
    [(symbol? x) (list x)]
    [(not (pair? x)) '()]
    [(eq? (car x) 'quote) '()]
    [(eq? (car x) 'lib) '()]
    [(eq? (car x) 'field) (free (cadr x))]
    [(eq? (car x) 'lambda) (remp (lambda (v) (memq v (cadr x))) (free (cddr x)))]
    [(eq? (car x) 'let)
     (append (apply append (map (lambda (b) (free (cadr b))) (cadr x)))
             (remp (lambda (v) (assq v (cadr x))) (free (cddr x))))]
    [else (append (free (car x)) (free (cdr x)))]))
;; x with each name of env replaced by its value, no name of a value caught
;; by a binding inside
(define (subst x env)
  (define (under names body k)
    (let* ([env (remp (lambda (e) (memq (car e) names)) env)]
           [caught (apply append (map (lambda (e) (free (cdr e))) env))]
           [renames (filter values (map (lambda (n) (and (memq n caught) (cons n (fresh n)))) names))]
           [body (if (null? renames) body (subst body renames))]
           [names (map (lambda (n) (cond [(assq n renames) => cdr] [else n])) names)])
      (k names (subst body env))))
  (cond
    [(null? env) x]
    [(symbol? x) (cond [(assq x env) => cdr] [else x])]
    [(not (pair? x)) x]
    [(memq (car x) '(quote lib)) x]
    [(eq? (car x) 'field) (list 'field (subst (cadr x) env) (caddr x))]
    [(eq? (car x) 'lambda) (under (cadr x) (cddr x) (lambda (names body) `(lambda ,names ,@body)))]
    [(eq? (car x) 'let)
     (let ([vals (map (lambda (b) (subst (cadr b) env)) (cadr x))])
       (under (map car (cadr x)) (cddr x) (lambda (names body) `(let ,(map list names vals) ,@body))))]
    [else (cons (subst (car x) env) (subst (cdr x) env))]))
(define (uses name x) (length (filter (lambda (v) (eq? v name)) (free x))))
;; A value that is a loop when written, or a call: not to be said twice,
;; nor moved into a loop
(define (heavy? x)
  (and (pair? x) (not (memq (car x) '(quote lib)))
       (or (memq (car x) '(lambda map filter reverse list append iota))
           (and (symbol? (car x)) (hashtable-ref kinds (car x) #f) #t)
           (exists heavy? x))))
(define (literal? x) (or (number? x) (string? x) (boolean? x) (and (pair? x) (eq? (car x) 'quote))))
(define (check? x)   ; a record's own check of its argument, which the Aether type is
  (and (pair? x) (eq? (car x) 'if) (= 4 (length x)) (pair? (caddr x)) (eq? (car (caddr x)) 'assertion-violation)))
;; A record field's default: what the function moi keeps for it gives
(define (default-of g)
  (let ([v ((#%$top-level-value g))])
    (cond [(null? v) '(quote ())] [(or (number? v) (string? v) (boolean? v)) v] [else (fail "a default that is no literal: " v)])))
;; The name the app gave what p is: p is bound to it, perhaps by way of
;; another name of moi's making. The expander renames the app's names too,
;; and keeps how they are written; its own are g and a number.
(define (made? n)
  (let ([s (symbol->string n)])
    (and (> (string-length s) 1) (char=? #\g (string-ref s 0)) (for-all char-numeric? (cdr (string->list s))))))
(define (said p body)
  (and (made? p) (pair? body) (eq? (car body) 'let) (= 1 (length (cadr body))) (eq? (cadr (car (cadr body))) p)
       (let ([n (car (car (cadr body)))]) (if (made? n) (said n (caddr body)) n))))
(define (simplify x)
  (cond
    [(not (pair? x)) x]
    [(eq? (car x) 'quote) x]
    [(eq? (car x) 'lib) (if (hashtable-ref kinds (cadr x) #f) (cadr x) x)]
    [(eq? (car x) 'field) x]
    ;; (fn [t] ...) arrives as a name of moi's making, bound to t inside: t it is
    [(and (eq? (car x) 'lambda) (= 1 (length (cadr x))) (null? (cdddr x)) (said (car (cadr x)) (caddr x)))
     => (lambda (name) (simplify `(lambda (,name) ,(subst (caddr x) (list (cons (car (cadr x)) name))))))]
    [(eq? (car x) 'lambda) `(lambda ,(cadr x) ,(body-of (cddr x)))]
    [(eq? (car x) 'begin) (body-of (cdr x))]
    ;; (or a b), as the expander leaves it
    [(and (eq? (car x) 'let) (= 1 (length (cadr x))) (null? (cdddr x)) (pair? (caddr x)) (eq? (car (caddr x)) 'if)
          (= 4 (length (caddr x))) (eq? (cadr (caddr x)) (caar (cadr x))) (eq? (caddr (caddr x)) (caar (cadr x))))
     (list 'or-else (simplify (cadr (car (cadr x)))) (simplify (cadddr (caddr x))))]
    [(eq? (car x) 'let)
     (let* ([bindings (map (lambda (b) (list (car b) (simplify (cadr b)))) (cadr x))]
            [body (body-of (cddr x))]
            [gone (filter (lambda (b)
                            (let ([v (cadr b)])
                              (or (symbol? v) (literal? v) (and (pair? v) (eq? (car v) 'lambda))
                                  (and (not (heavy? v)) (<= (uses (car b) body) 1)))))
                          bindings)]
            [kept (remp (lambda (b) (memq b gone)) bindings)]
            [body (if (null? gone) body (simplify (subst body (map (lambda (b) (cons (car b) (cadr b))) gone))))])
       (if (null? kept) body `(let ,kept ,body)))]
    [else
     (let* ([x (map simplify x)] [f (car x)])
       (cond
         ;; (field-ref record 'name where)
         [(and (equal? f '(lib field-ref)) (pair? (caddr x))) (list 'field (cadr x) (cadr (caddr x)))]
         [(and (symbol? f) (hashtable-ref accessors f #f)) => (lambda (name) (list 'field (cadr x) name))]
         ;; a record field's default, kept by moi as a function of no arguments
         [(and (pair? f) (eq? (car f) 'lib) (null? (cdr x)) (hashtable-ref gens (cadr f) #f))
          => default-of]
         [(and (symbol? f) (null? (cdr x)) (made? f) (hashtable-ref gens f #f)) => default-of]
         [(and (pair? f) (eq? (car f) 'lambda) (= (length (cadr f)) (length (cdr x))))
          (simplify `(let ,(map list (cadr f) (cdr x)) ,(caddr f)))]
         [(and (symbol? f) (eq? (hashtable-ref kinds f #f) 'inline))
          (simplify `(let ,(map list (hashtable-ref params-of f #f) (cdr x)) ,(hashtable-ref bodies f #f)))]
         [else x]))]))
(define (body-of forms)
  (let* ([forms (map simplify forms)]
         [forms (let loop ([xs forms]) (cond [(null? (cdr xs)) xs] [(or (check? (car xs)) (equal? (car xs) '(void))) (loop (cdr xs))] [else (cons (car xs) (loop (cdr xs)))]))])
    (if (null? (cdr forms)) (car forms) (cons 'begin forms))))

;; A body, with the names in scope around it
(define (expand-body params body)
  (let ([x (plain (expand `(lambda ,params (moi-form ,body ())) env))])
    (unless (and (pair? x) (eq? (car x) 'lambda)) (fail "unexpected expansion: " x))
    (body-of (cddr x))))
;; A view's body as moi's defview leaves it: the key its first element
;; takes is the view's name
(define (expand-view form)
  (let ([x (plain (expand `(moi-form ,form ()) env))] [name (cadr form)] [params (caddr form)])
    (let ([found (let find ([x x])
                   (cond [(not (pair? x)) #f]
                         [(and (eq? (car x) 'lambda) (pair? (cddr x)) (pair? (caddr x)) (eq? (car (caddr x)) 'let)
                               (equal? (map car (cadr (caddr x))) '(result)))
                          x]
                         [else (or (find (car x)) (find (cdr x)))]))])
      (unless found (fail "unexpected expansion of view " name))
      (let ([body (cadr (car (cadr (caddr found))))] [given (cadr found)])
        (simplify (if (= (length given) (+ 1 (length params)))
                      (subst body (list (cons (car given) `(quote ,(string->symbol (format "view/~a" name))))))
                      body))))))

;; ---- types ----

;; A field that starts as #f is a bool until something else is put in it,
;; when it is an optional; one that starts as '() is a list of what is put in it
(define (field-type t)
  (cond [(eq? t 'maybe) "bool"] [(eq? t 'nil) (fail "a list field is never given anything: say its type in port.inc")] [else t]))
(define (ends? t suffix) (let ([n (string-length t)] [m (string-length suffix)]) (and (>= n m) (string=? (substring t (- n m) n) suffix))))

(define (type-of x locals)
  (define (with-params names ts) (append (map cons names ts) locals))
  (cond
    [(and (integer? x) (exact? x)) "int"] [(number? x) "float"] [(string? x) "string"] [(boolean? x) "bool"]
    [(symbol? x) (cond [(assq x locals) => cdr] [(hashtable-ref types x #f)] [else (fail "no type for " x ": say it in port.inc")])]
    [(pair? x)
     (let ([f (car x)])
       (cond
         [(eq? f 'quote) (cond [(symbol? (cadr x)) "string"] [(null? (cadr x)) "nil"]
                               [(pair? (car (cadr x))) "FieldError[]"] [else "Msg"])]
         [(eq? f 'or-else) (let ([t (type-of (cadr x) locals)]) (if (ends? t "?") (substring t 0 (- (string-length t) 1)) t))]
         [(equal? f '(lib with-effects)) (type-of (cadr x) locals)]
         [(memq f '(for-all string=?)) "bool"]
         [(eq? f 'field)
          (let* ([t (type-of (cadr x) locals)] [fields (or (hashtable-ref structs (string->symbol t) #f) (fail t " has no fields"))])
            (field-type (or (cdr (or (assq (caddr x) fields) (fail t " has no field " (caddr x)))) (fail "no type for " t "'s " (caddr x) ": say it in port.inc"))))]
         [(eq? f 'let) (type-of (caddr x) (append (map (lambda (b) (cons (car b) (type-of (cadr b) locals))) (cadr x)) locals))]
         [(eq? f 'begin) (type-of (car (last-pair x)) locals)]
         [(memq f '(format string-append number->string)) "string"]
         [(memq f '(+ - * add1 sub1 max min)) (type-of (cadr x) locals)]
         [(memq f '(= < > <= >= not eq? eqv? equal? null?)) "bool"]
         [(eq? f 'length) "int"]
         [(eq? f 'iota) "int[]"]
         [(eq? f 'list->vector) (type-of (cadr x) locals)]
         [(eq? f 'if) (type-of (caddr x) locals)]
         [(eq? f 'list)
          (if (and (pair? (cdr x)) (pair? (cadr x)) (eq? (car (cadr x)) 'quote) (symbol? (cadr (cadr x)))) "Msg"
              (string-append (type-of (cadr x) locals) "[]"))]
         [(memq f '(filter)) (type-of (caddr x) locals)]
         [(eq? f 'reverse) (type-of (cadr x) locals)]
         [(and (eq? f 'map) (pair? (cadr x)) (eq? (car (cadr x)) 'lambda))
          (string-append (type-of (caddr (cadr x)) (with-params (cadr (cadr x)) (list (elem (type-of (caddr x) locals))))) "[]")]
         [(equal? f '(lib get)) (type-of (cadr x) locals)]
         [(and (symbol? f) (hashtable-ref structs f #f)) (symbol->string f)]
         [(and (symbol? f) (memq (hashtable-ref kinds f #f) '(fn)))
          (or (hashtable-ref types f #f)
              (let ([t (type-of (hashtable-ref bodies f #f)
                                (map cons (hashtable-ref params-of f #f)
                                     (or (hashtable-ref param-types f #f) (fail f " is never called: no types for what it takes"))))])
                (hashtable-set! types f t) t))]
         [else (fail "no type for " x)]))]
    [else (fail "no type for " x)]))

;; The types the app's values leave unsaid, from how the app uses them: a
;; record's fields from the records it makes, a function's parameters from
;; its calls, a message's parts from where it is made.
(define (discover x locals)
  (define (each xs) (for-each (lambda (a) (discover a locals)) xs))
  (when (pair? x)
    (let ([f (car x)])
      (cond
        [(eq? f 'quote)
         (when (and (pair? (cadr x)) (symbol? (car (cadr x)))) (hashtable-set! tags (car (cadr x)) '()))]
        [(memq f '(lib field)) (void)]
        [(and (equal? f '(lib lazy-column)) (>= (length x) 5) (pair? (list-ref x 4)) (eq? (car (list-ref x 4)) 'lambda))
         (discover (caddr x) locals)
         (discover (caddr (list-ref x 4)) (cons (cons (car (cadr (list-ref x 4))) (elem (type-of (caddr x) locals))) locals))]
        [(eq? f 'let)
         (each (map cadr (cadr x)))
         (discover (caddr x) (append (map (lambda (b) (cons (car b) (type-of (cadr b) locals))) (cadr x)) locals))]
        [(and (memq f '(map filter)) (pair? (cadr x)) (eq? (car (cadr x)) 'lambda))
         (discover (caddr x) locals)
         (discover (caddr (cadr x)) (cons (cons (car (cadr (cadr x))) (elem (type-of (caddr x) locals))) locals))]
        [(and (eq? f 'list) (pair? (cdr x)) (pair? (cadr x)) (eq? (car (cadr x)) 'quote) (symbol? (cadr (cadr x))))
         (each (cddr x))
         (hashtable-set! tags (cadr (cadr x)) (map (lambda (a) (type-of a locals)) (cddr x)))]
        [(and (symbol? f) (hashtable-ref structs f #f))
         => (lambda (fields)
              (each (cdr x))
              (for-each
                (lambda (field a)
                  (let ([t (try (lambda () (type-of a locals)))])
                    (cond [(not t) (void)]
                          [(not (cdr field)) (set-cdr! field t)]
                          [(and (eq? (cdr field) 'maybe) (not (string=? t "bool"))) (set-cdr! field (if (ends? t "?") t (string-append t "?")))]
                          [(and (eq? (cdr field) 'nil) (ends? t "[]")) (set-cdr! field t)])))
                fields (cdr x)))]
        [(and (equal? f '(lib event-fn)) (quoted? (cadr x)))
         (unless (hashtable-ref tags (cadr (cadr x)) #f) (hashtable-set! tags (cadr (cadr x)) '("string")))]
        [(and (symbol? f) (memq (hashtable-ref kinds f #f) '(fn view)))
         (each (cdr x))
         (unless (hashtable-ref param-types f #f)
           (let ([ts (map (lambda (a) (type-of a locals)) (cdr x))])
             (hashtable-set! param-types f ts)
             (discover (hashtable-ref bodies f #f) (map cons (hashtable-ref params-of f #f) ts))))]
        [else (for-each (lambda (a) (discover a locals)) x)]))))

;; ---- expressions ----

(define out #f)
(define (line depth . xs)
  (display (make-string (* 4 depth) #\space) out) (for-each (lambda (x) (display x out)) xs) (newline out))
(define (untranslated depth x) (line depth "// untranslated: " (str x)))
;; What a thunk writes, and what it gives
(define (capture thunk)
  (let ([saved out] [port (open-output-string)])
    (set! out port)
    (let ([v (thunk)]) (set! out saved) (cons (get-output-string port) v))))

(define (str s) (let ([o (open-output-string)]) (write s o) (get-output-string o)))
(define (join xs sep) (if (null? xs) "" (fold-left (lambda (a b) (string-append a sep b)) (car xs) (cdr xs))))
(define (float x) (if (and (number? x) (exact? x)) (string-append (number->string x) ".0") (number->string x)))
(define (escaped s) (apply string-append (map (lambda (c) (if (memv c '(#\" #\\ #\$)) (string #\\ c) (string c))) (string->list s))))
(define infix '((+ . "+") (- . "-") (* . "*") (= . "==") (< . "<") (> . ">") (<= . "<=") (>= . ">=")))
;; A signal or a value the app names is a module var, app_ before its name:
;; a program's module var takes over a local of the same name in every
;; module the program imports (GAPS.md), and aether-ui has locals called
;; items, model and the like.
(define (var-name x locals)
  (if (and (memq (hashtable-ref kinds x #f) '(signal def)) (not (assq x locals)))
      (string-append "app_" (snake x))
      (snake x)))
;; A name whose value may be moi's #f: an Aether optional
(define (optional? x locals)
  (cond [(symbol? x)
         (let ([t (cond [(assq x locals) => cdr] [else (hashtable-ref types x #f)])])
           (and t (ends? t "?")))]
        [(and (pair? x) (eq? (car x) 'field)) (let ([t (try (lambda () (type-of x locals)))]) (and t (ends? t "?")))]
        [else #f]))
;; An optional as it is, not taken to be there
(define (raw x locals depth)
  (if (symbol? x) (var-name x locals) (string-append (value (cadr x) locals depth) "." (snake (caddr x)))))
;; A value where a type is wanted: #f where it may be nothing is none, an
;; optional goes as it is, '() is no elements
(define (value-as x t locals depth)
  (cond [(and (eq? x #f) (ends? t "?")) "none"]
        [(and (ends? t "?") (optional? x locals)) (raw x locals depth)]
        [(equal? x '(quote ())) "[]"]
        [else (value x locals depth)]))
;; A test: an optional is true when it is there
(define (truth x locals depth)
  (cond [(optional? x locals) (string-append (raw x locals depth) " != none")]
        [(and (pair? x) (eq? (car x) 'not) (optional? (cadr x) locals)) (string-append (raw (cadr x) locals depth) " == none")]
        [else (value x locals depth)]))
(define temps 0)
(define (temp) (set! temps (+ temps 1)) (format "r~a" temps))

;; An expression's Aether. What it needs said first (a list built by a
;; loop, a name bound) is written at depth, before the line the expression
;; goes in. into, when given, is the name a built list or a count is to
;; have.
(define value
  (case-lambda
    [(x locals depth) (value x locals depth #f)]
    [(x locals depth into)
     (define (v a) (value a locals depth))
     (define (lambda? a) (and (pair? a) (eq? (car a) 'lambda) (= 1 (length (cadr a)))))
     ;; for <the lambda's name> in <xs> { ... }: its body's value, and the locals in it
     (define (over fn xs k)
       (let* ([name (car (cadr fn))] [list (v xs)] [inner (cons (cons name (elem (type-of xs locals))) locals)])
         (k name list inner)))
     (cond
       [(string? x) (str x)]
       [(boolean? x) (if x "true" "false")]
       [(number? x) (number->string x)]
       [(symbol? x)
        (cond
          [(and (eq? (hashtable-ref kinds x #f) 'computed) (not (assq x locals))) (string-append (snake x) "()")]
          ;; a value that may be #f is an optional: here it is taken to be there
          [(optional? x locals) (string-append (var-name x locals) "!")]
          [else (var-name x locals)])]
       [(not (pair? x)) (string-append "/* untranslated: " (str x) " */")]
       [(and (eq? (car x) 'quote) (symbol? (cadr x))) (str (symbol->string (cadr x)))]
       ;; a message: '(reverse-order), (list :toggle id)
       [(and (eq? (car x) 'quote) (pair? (cadr x)) (symbol? (car (cadr x))) (null? (cdr (cadr x))))
        (string-append "msg(" (str (symbol->string (car (cadr x)))) ")")]
       [(and (eq? (car x) 'list) (pair? (cdr x)) (pair? (cadr x)) (eq? (car (cadr x)) 'quote) (symbol? (cadr (cadr x))))
        (let ([tag (str (symbol->string (cadr (cadr x))))] [rest (cddr x)])
          (cond [(null? rest) (string-append "msg(" tag ")")]
                [(and (null? (cdr rest)) (string=? (type-of (car rest) locals) "int")) (string-append "msg_n(" tag ", " (v (car rest)) ")")]
                [(and (null? (cdr rest)) (string=? (type-of (car rest) locals) "string")) (string-append "msg_s(" tag ", " (v (car rest)) ")")]
                [else (string-append "/* untranslated: " (str x) " */")]))]
       [(eq? (car x) 'field) (string-append (v (cadr x)) "." (snake (caddr x)) (if (optional? x locals) "!" ""))]
       [(and (symbol? (car x)) (hashtable-ref structs (car x) #f))
        => (lambda (fields)
             (string-append (symbol->string (car x)) " { "
               (join (map (lambda (field a) (string-append (snake (car field)) ": " (value-as a (field-type (cdr field)) locals depth))) fields (cdr x)) ", ") " }"))]
       ;; what a form says is wrong: '((name . "Enter your name"))
       [(and (eq? (car x) 'quote) (pair? (cadr x)) (pair? (car (cadr x))))
        (let ([r (or into (temp))])
          (line depth r " = make([]FieldError, 0)")
          (for-each (lambda (e) (line depth r ".push(FieldError { key: " (str (symbol->string (car e))) ", text: " (str (cdr e)) " })")) (cadr x))
          r)]
       [(equal? x '(quote ())) "[]"]
       [(eq? (car x) 'or-else)
        (if (optional? (cadr x) locals)
            (string-append "(" (raw (cadr x) locals depth) " ?? " (v (caddr x)) ")")
            (string-append (v (cadr x)) " || " (v (caddr x))))]
       [(and (eq? (car x) 'for-all) (eq? (cadr x) 'char-whitespace?) (pair? (caddr x)) (eq? (car (caddr x)) 'string->list))
        (string-append "blank(" (v (cadr (caddr x))) ")")]
       [(and (eq? (car x) 'string=?) (= 3 (length x))) (string-append (v (cadr x)) " == " (v (caddr x)))]
       [(and (eq? (car x) 'if) (= 4 (length x)) (eq? (cadddr x) #f))
        (string-append (truth (cadr x) locals depth) " && " (truth (caddr x) locals depth))]
       [(eq? (car x) 'let)
        (let ([locals (fold-left
                        (lambda (locals b)
                          (let* ([name (snake (car b))] [text (value (cadr b) locals depth name)])
                            (unless (string=? text name) (line depth name " = " text))
                            (cons (cons (car b) (type-of (cadr b) locals)) locals)))
                        locals (cadr x))])
          (value (caddr x) locals depth into))]
       [(and (eq? (car x) 'format) (string? (cadr x)))
        (let loop ([cs (string->list (cadr x))] [args (cddr x)] [acc '()])
          (cond
            [(null? cs) (string-append "\"" (apply string-append (reverse acc)) "\"")]
            [(and (char=? (car cs) #\~) (pair? (cdr cs)) (memv (cadr cs) '(#\a #\s #\d)) (pair? args))
             (loop (cddr cs) (cdr args) (cons (string-append "${" (v (car args)) "}") acc))]
            [else (loop (cdr cs) args (cons (escaped (string (car cs))) acc))]))]
       [(eq? (car x) 'string-append)
        (string-append "\"" (apply string-append (map (lambda (a) (if (string? a) (escaped a) (string-append "${" (v a) "}"))) (cdr x))) "\"")]
       [(and (assq (car x) infix) (= 3 (length x)))
        (string-append (v (cadr x)) " " (cdr (assq (car x) infix)) " " (v (caddr x)))]
       ;; equal, where one may not be there: an optional is compared as it is
       [(and (memq (car x) '(eqv? eq? equal? =)) (= 3 (length x)) (or (optional? (cadr x) locals) (optional? (caddr x) locals)))
        (let ([side (lambda (a) (if (optional? a locals) (raw a locals depth) (v a)))])
          (if (optional? (cadr x) locals)
              (string-append (side (cadr x)) " == " (side (caddr x)))
              (string-append (side (caddr x)) " == " (side (cadr x)))))]
       [(and (memq (car x) '(eqv? eq? equal?)) (= 3 (length x))) (string-append (v (cadr x)) " == " (v (caddr x)))]
       [(eq? (car x) 'list->vector) (value (cadr x) locals depth into)]
       [(eq? (car x) 'iota)
        (let ([r (or into (temp))] [i (temp)])
          (line depth r " = make([]int, 0)")
          (line depth "for " i " in 0.." (v (cadr x)) " { " r ".push(" i ") }")
          r)]
       [(eq? (car x) 'add1) (string-append (v (cadr x)) " + 1")]
       [(eq? (car x) 'sub1) (string-append (v (cadr x)) " - 1")]
       [(eq? (car x) 'not) (let ([a (v (cadr x))]) (if (pair? (cadr x)) (if (eq? (car (cadr x)) 'field) (string-append "!" a) (string-append "!(" a ")")) (string-append "!" a)))]
       ;; how many of a list pass a test
       [(and (eq? (car x) 'length) (pair? (cadr x)) (eq? (car (cadr x)) 'filter) (lambda? (cadr (cadr x))))
        (let ([n (or into (temp))])
          (line depth n " = 0")
          (over (cadr (cadr x)) (caddr (cadr x))
            (lambda (name list inner)
              (line depth "for " (snake name) " in " list " {")
              (line (+ depth 1) "if " (value (caddr (cadr (cadr x))) inner (+ depth 1)) " { " n " = " n " + 1 }")
              (line depth "}")))
          n)]
       [(eq? (car x) 'length) (string-append (v (cadr x)) ".len")]
       [(and (eq? (car x) 'map) (lambda? (cadr x)))
        (let ([r (or into (temp))])
          (line depth r " = make([]" (elem (type-of x locals)) ", 0)")
          (over (cadr x) (caddr x)
            (lambda (name list inner)
              (line depth "for " (snake name) " in " list " {")
              (line (+ depth 1) r ".push(" (value (caddr (cadr x)) inner (+ depth 1)) ")")
              (line depth "}")))
          r)]
       [(and (eq? (car x) 'filter) (lambda? (cadr x)))
        (let ([r (or into (temp))])
          (line depth r " = make([]" (elem (type-of x locals)) ", 0)")
          (over (cadr x) (caddr x)
            (lambda (name list inner)
              (line depth "for " (snake name) " in " list " {")
              (line (+ depth 1) "if " (value (caddr (cadr x)) inner (+ depth 1)) " { " r ".push(" (snake name) ") }")
              (line depth "}")))
          r)]
       [(eq? (car x) 'reverse)
        (let ([r (or into (temp))] [list (v (cadr x))] [i (temp)])
          (line depth r " = make([]" (elem (type-of x locals)) ", 0)")
          (line depth "for " i " in 0.." list ".len { " r ".push(" list "[" list ".len - 1 - " i "]) }")
          r)]
       [(eq? (car x) 'list)
        (let ([r (or into (temp))])
          (line depth r " = make([]" (elem (type-of x locals)) ", 0)")
          (for-each (lambda (a) (line depth r ".push(" (v a) ")")) (cdr x))
          r)]
       [(and (eq? (car x) 'if) (= 4 (length x)))
        (let* ([test (truth (cadr x) locals depth)]
               [a (capture (lambda () (value (caddr x) locals (+ depth 1))))]
               [b (capture (lambda () (value (cadddr x) locals (+ depth 1))))])
          (if (and (string=? (car a) "") (string=? (car b) ""))
              (string-append "if " test " { " (cdr a) " } else { " (cdr b) " }")
              (let ([r (or into (temp))])
                (line depth "if " test " {")
                (display (car a) out) (line (+ depth 1) r " = " (cdr a))
                (line depth "} else {")
                (display (car b) out) (line (+ depth 1) r " = " (cdr b))
                (line depth "}")
                r)))]
       ;; (reactive/get cell): a signal is its var, a computed value its function
       [(equal? (car x) '(lib get)) (v (cadr x))]
       [(and (symbol? (car x)) (memq (hashtable-ref kinds (car x) #f) '(fn view computed)))
        (string-append (snake (car x)) "(" (join (map v (cdr x)) ", ") ")")]
       [else (string-append "/* untranslated: " (str x) " */")])]))

;; ---- elements ----

(define (quoted? x) (and (pair? x) (eq? (car x) 'quote) (symbol? (cadr x))))
(define (word x) (str (symbol->string (cadr x))))
(define (lib-call? x name) (and (pair? x) (equal? (car x) (list 'lib name))))
(define (no x) (string-append "/* untranslated: " (str x) " */"))
;; An argument of a constructor, by what the manifest calls it
(define (argument role x locals depth)
  (define (v) (value x locals depth))
  (define (token f) (cond [(number? x) (float x)] [(quoted? x) (string-append f "(" (word x) ")")] [else (v)]))
  (cond
    [(string=? role "key")
     (cond [(quoted? x) (word x)]
           [(string=? (type-of x locals) "string") (v)]
           [else (string-append "\"${" (v) "}\"")])]
    [(member role '("gap" "padding" "pad" "start" "top" "end" "bottom")) (token "space")]
    [(string=? role "radius") (token "radius")]
    [(string=? role "size") (if x (token "type_size") "0.0")]
    [(member role '("weight" "color")) (cond [(not x) "\"\""] [(quoted? x) (word x)] [else (no x)])]
    [(member role '("align" "finish" "icon" "curve" "mode")) (if (quoted? x) (word x) (no x))]
    [(member role '("width" "height"))
     (cond [(not x) "fill()"]
           [(number? x) (string-append "fixed(" (float x) ")")]
           [(and (lib-call? x 'flex) (for-all (lambda (a) (or (number? a) (not a))) (cdr x)))
            (let ([a (cdr x)])
              (string-append "flex(" (float (car a)) ", " (if (pair? (cdr a)) (float (cadr a)) "0.0") ", "
                             (if (and (pair? (cdr a)) (caddr a)) (float (caddr a)) "-1.0") ")"))]
           [else (no x)])]
    [(member role '("name" "message" "flag" "checked?" "text" "pending?" "submit")) (v)]
    [(string=? role "kind") (if (quoted? x) (word x) (no x))]
    [(string=? role "errors") (value-as x "FieldError[]" locals depth)]
    [(string=? role "attempt") (if (optional? x locals) (string-append "(" (raw x locals depth) " ?? 0)") (v))]
    [(string=? role "on-change") (if (and (lib-call? x 'event-fn) (= 2 (length x)) (quoted? (cadr x))) (word (cadr x)) (no x))]
    [(string=? role "action") (if x (no x) 'none)]
    [else (no x)]))
;; moi_ui.ae's words so far
(define known '(inset surface column row scroll-view spacer label button icon-button checkmark
                size keyed selected typography corner-radius transition
                content-padding scroll-indicators live-region
                form field checkbox status disabled))
;; The elements a list is of: each in turn, and a map's once for each of
;; what it maps over
(define (children depth x locals)
  (cond
    [(equal? x '(quote ())) (void)]
    [(and (pair? x) (eq? (car x) 'list)) (for-each (lambda (k) (element depth k locals)) (cdr x))]
    [(and (pair? x) (eq? (car x) 'append)) (for-each (lambda (k) (children depth k locals)) (cdr x))]
    [(and (pair? x) (eq? (car x) 'cons)) (element depth (cadr x) locals) (children depth (caddr x) locals)]
    [(and (pair? x) (eq? (car x) 'map) (pair? (cadr x)) (eq? (car (cadr x)) 'lambda) (= 1 (length (cadr (cadr x)))))
     (let ([name (car (cadr (cadr x)))])
       (line depth "for " (snake name) " in " (value (caddr x) locals depth) " {")
       (element (+ depth 1) (caddr (cadr x)) (cons (cons name (elem (type-of (caddr x) locals))) locals))
       (line depth "}"))]
    [else (untranslated depth x)]))
;; An element: a constructor's call with its children in its block, a
;; wrapper's with the element it is of in its, or a view of the app's own
(define (element depth x locals)
  (define (construct name args rest)
    (let ([roles (roles-for name (+ (length args) (if rest 1 0)))])
      (if (not (and roles (memq name known)))
          (untranslated depth x)
          (let loop ([roles roles] [args args] [vals '()] [kids '()])
            (cond
              [(null? args)
               (let* ([vals (if (and (eq? name 'content-padding) (= 1 (length vals))) (make-list 4 (car vals)) vals)]   ; one padding is all four
                      [call (string-append (snake name) "(" (join (reverse vals) ", ") ")")])
                 (if (and (null? kids) (not rest)) (line depth call)
                     (begin (line depth call " {")
                            (for-each (lambda (k) (element (+ depth 1) k locals)) (reverse kids))
                            (when rest (children (+ depth 1) rest locals))
                            (line depth "}"))))]
              [(null? roles) (untranslated depth x)]
              [(string=? (car roles) "children ...") (loop roles (cdr args) vals (cons (car args) kids))]
              [(element-role? (car roles)) (loop (cdr roles) (cdr args) vals (cons (car args) kids))]
              [else (let ([a (argument (car roles) (car args) locals depth)])
                      (loop (cdr roles) (cdr args) (if (eq? a 'none) vals (cons a vals)) kids))])))))
  (cond
    ;; (lazy-column key items key-of render extent): the row's function is
    ;; given a row's number, and its element the key key-of gives its item
    [(and (lib-call? x 'lazy-column) (>= (length x) 5) (pair? (list-ref x 4)) (eq? (car (list-ref x 4)) 'lambda)
          (= 1 (length (cadr (list-ref x 4)))))
     (let* ([items (caddr x)] [key-of (cadddr x)] [render (list-ref x 4)] [item (car (cadr render))]
            [list (value items locals depth)] [i (temp)]
            [inner (cons (cons item (elem (type-of items locals))) locals)])
       (line depth "lazy_column(" (argument "key" (cadr x) locals depth) ", " list ".len, "
             (if (= (length x) 6) (float (list-ref x 5)) "56.0") ") callback |" i ": int| {")
       (line (+ depth 1) (snake item) " = " list "[" i "]")
       (line (+ depth 1) "keyed(" (argument "key" (if (eq? key-of 'values) item (simplify (list key-of item))) inner (+ depth 1)) ") {")
       (element (+ depth 2) (caddr render) inner)
       (line (+ depth 1) "}")
       (line depth "}"))]
    [(and (pair? x) (pair? (car x)) (eq? (caar x) 'lib) (hashtable-ref ctors (cadar x) #f))
     (construct (cadar x) (cdr x) #f)]
    ;; (apply constructor argument ... children)
    [(and (pair? x) (eq? (car x) 'apply) (pair? (cadr x)) (eq? (car (cadr x)) 'lib) (hashtable-ref ctors (cadr (cadr x)) #f))
     (let* ([args (reverse (cddr x))]) (construct (cadr (cadr x)) (reverse (cdr args)) (car args)))]
    [(and (pair? x) (symbol? (car x)) (memq (hashtable-ref kinds (car x) #f) '(view)))
     (line depth (value x locals depth))]
    [(and (pair? x) (eq? (car x) 'let))
     (let ([locals (fold-left
                     (lambda (locals b)
                       (let* ([name (snake (car b))] [text (value (cadr b) locals depth name)])
                         (unless (string=? text name) (line depth name " = " text))
                         (cons (cons (car b) (type-of (cadr b) locals)) locals)))
                     locals (cadr x))])
       (element depth (caddr x) locals))]
    [(and (pair? x) (eq? (car x) 'if) (= 4 (length x)))
     (line depth "if " (truth (cadr x) locals depth) " {") (element (+ depth 1) (caddr x) locals)
     (unless (equal? (cadddr x) '(void)) (line depth "} else {") (element (+ depth 1) (cadddr x) locals))
     (line depth "}")]
    [else (untranslated depth x)]))

;; What an update's arm does before its result
(define (effect depth x locals)
  (cond
    ;; (reactive/update! signal f)
    [(and (pair? x) (equal? (car x) '(lib update!)) (symbol? (cadr x)) (memq (caddr x) '(add1 sub1)))
     (line depth (var-name (cadr x) locals) " = " (value (list (caddr x) (cadr x)) locals depth))]
    [(and (pair? x) (equal? (car x) '(lib set-value!)) (symbol? (cadr x)))
     (line depth (var-name (cadr x) locals) " = " (value (caddr x) locals depth))]
    ;; (state/after key seconds), every, cancel
    [(and (pair? x) (member (car x) '((lib after) (lib every))) (quoted? (cadr x)))
     (line depth (cadr (car x)) "_timer(" (word (cadr x)) ", " (float (caddr x)) ")")]
    [(and (pair? x) (equal? (car x) '(lib cancel)) (quoted? (cadr x)))
     (line depth "cancel_timer(" (word (cadr x)) ")")]
    [else (untranslated depth x)]))
(define (effects? x) (and (pair? x) (not (eq? (car x) 'quote)) (or (equal? (car x) '(lib with-effects)) (exists effects? x))))
;; What a function gives, of type t: the last of its body, after what it
;; does first. (with-effects model effect ...) asks for its effects, then
;; gives the model.
(define (result depth x locals t)
  (cond
    [(and (pair? x) (eq? (car x) 'begin))
     (let loop ([xs (cdr x)])
       (if (null? (cdr xs)) (result depth (car xs) locals t)
           (begin (effect depth (car xs) locals) (loop (cdr xs)))))]
    [(and (pair? x) (equal? (car x) '(lib with-effects)))
     (let ([model (value-as (cadr x) t locals depth)])
       (for-each (lambda (e) (effect depth e locals)) (cddr x))
       (line depth "return " model))]
    [(and (pair? x) (eq? (car x) 'if) (= 4 (length x)) (effects? x))
     (line depth "if " (truth (cadr x) locals depth) " {")
     (result (+ depth 1) (caddr x) locals t)
     (line depth "}")
     (result depth (cadddr x) locals t)]
    [else (line depth "return " (value-as x t locals depth))]))

;; ---- top-level forms ----

(define (params-text params ts)
  (join (map (lambda (p t) (string-append (snake p) ": " t)) params ts) ", "))
(define (arrow xs) (cdr (memq '=> xs)))
;; An arm's pattern: a name is bound, _ is anything, :save is that symbol
(define (keyword? p) (and (symbol? p) (char=? #\: (string-ref (symbol->string p) 0))))
(define (binder? p) (and (symbol? p) (not (eq? p '_)) (not (keyword? p))))
(define (arm-guard arm) (let ([rest (cddr arm)]) (and (eq? (car rest) 'when) (cadr rest))))
;; A message carries at most an int and a string
(define (carried? ts) (and (<= (length (filter (lambda (t) (string=? t "int")) ts)) 1)
                           (<= (length (filter (lambda (t) (string=? t "string")) ts)) 1)
                           (for-all (lambda (t) (member t '("int" "string"))) ts)))
(define (arm-locals arm)
  (if (eq? (car arm) 'on)
      (let ([ts (hashtable-ref tags (car (cadr arm)) '())] [pattern (cdr (cadr arm))])
        (if (= (length ts) (length pattern))
            (filter values (map (lambda (p t) (and (binder? p) (cons p t))) pattern ts))
            '()))
      '()))
(define (emit-form x)
  (define head (and (pair? x) (car x)))
  (define name (and (pair? x) (pair? (cdr x)) (cadr x)))
  (set! temps 0)
  (case head
    [(import view/run defstruct) (void)]
    [(defsignal)
     (line 0 "var app_" (snake name) " = " (value (caddr x) '() 0)) (newline out)]
    [(defcomputed)
     (line 0 (snake name) "() -> " (hashtable-ref types name #f) " { return " (value (hashtable-ref bodies name #f) '() 0) " }") (newline out)]
    ;; a value the app names: a var, given its value as the app starts
    [(def)
     (let ([t (hashtable-ref types name #f)])
       (line 0 "var app_" (snake name) ": " t " = " (zero t))
       (line 0 (snake name) "_value() -> " t " {")
       (result 1 (hashtable-ref bodies name #f) '() t)
       (line 0 "}") (newline out))]
    [(defn defview defmemo)
     (let ([params (hashtable-ref params-of name #f)] [ts (hashtable-ref param-types name #f)] [body (hashtable-ref bodies name #f)])
       (cond
         [(eq? (hashtable-ref kinds name #f) 'inline)
          (line 0 "// " name " takes a function: it is written out where it is called.") (newline out)]
         [(not ts)
          (line 0 "// " name " is not called from the app's view or update: it is not here.") (newline out)]
         [(eq? head 'defn)
          (let* ([locals (map cons params ts)] [t (type-of (cons name params) locals)])
            (line 0 (snake name) "(" (params-text params ts) ") -> " t " {")
            (result 1 body locals t)
            (line 0 "}") (newline out))]
         [else
          (line 0 (snake name) "(" (params-text params ts) ") {")
          (element 1 body (map cons params ts))
          (line 0 "}") (newline out)]))]
    [(defevent)
     (let* ([state (car (caddr x))] [event (cadr (caddr x))]
            [st (hashtable-ref types state #f)] [locals (list (cons state st) (cons event "Msg"))])
       (line 0 (snake name) "(" (snake state) ": " st ", " (snake event) ": Msg) -> " st " {")
       (for-each
         (lambda (arm prepared)
           (let ([guard (car prepared)] [body (cdr prepared)])
             (cond
               [(eq? (car arm) 'on)
                (let* ([tag (car (cadr arm))] [pattern (cdr (cadr arm))] [ts (hashtable-ref tags tag '())]
                       [part (lambda (t) (string-append (snake event) (if (string=? t "int") ".n" ".s")))]
                       [bound (arm-locals arm)])
                  (if (or (not (= (length pattern) (length ts))) (not (carried? ts)))
                      (untranslated 1 arm)
                      (begin
                        (line 1 "if " (snake event) ".tag == " (str (symbol->string tag))
                              ;; a part of the message the arm names outright: :save
                              (apply string-append
                                (map (lambda (p t) (if (keyword? p) (string-append " && " (part t) " == " (str (substring (symbol->string p) 1 (string-length (symbol->string p))))) ""))
                                     pattern ts))
                              " {")
                        (for-each (lambda (p t) (when (binder? p) (line 2 (snake p) " = " (part t)))) pattern ts)
                        (if guard
                            (begin (line 2 "if " (truth guard (append bound locals) 2) " {")
                                   (result 3 body (append bound locals) st)
                                   (line 2 "}"))
                            (result 2 body (append bound locals) st))
                        (line 1 "}"))))]
               [else (result 1 body locals st)])))
         (cdddr x) (hashtable-ref bodies name #f))
       (line 0 "}") (newline out))]
    [else (untranslated 0 x) (newline out)]))

;; Each form is expanded, simplified and then given to moi itself, in the
;; order the app has them, so each sees the records and macros before it.
(define (prepare! x)
  (define head (and (pair? x) (car x)))
  (define name (and (pair? x) (pair? (cdr x)) (cadr x)))
  (define (keep! kind params body)
    (when show-forms (pretty-print (list name kind params body) (current-error-port)))
    (hashtable-set! kinds name kind) (hashtable-set! params-of name params) (hashtable-set! bodies name body))
  (case head
    [(defstruct)
     (let ([fields (map (lambda (f)
                          (cond [(not (pair? f)) (cons f #f)]
                                [(eq? (cadr f) #f) (cons (car f) 'maybe)]
                                [(equal? (cadr f) '(quote ())) (cons (car f) 'nil)]
                                [else (cons (car f) (type-of (cadr f) '()))]))
                        (cddr x))])
       (hashtable-set! kinds name 'struct)
       (hashtable-set! structs name fields)
       (for-each (lambda (f) (hashtable-set! accessors (string->symbol (format "~a-~a" name (car f))) (car f))) fields))]
    [(defsignal) (hashtable-set! kinds name 'signal) (hashtable-set! types name (type-of (caddr x) '()))]
    [(defcomputed) (keep! 'computed '() (expand-body '() (caddr x)))]
    [(def) (keep! 'def '() (expand-body '() (caddr x)))]
    [(defn)
     (let* ([params (caddr x)] [body (expand-body params (cons 'begin (cdddr x)))]
            [calls? (let applied? ([b body])
                      (and (pair? b) (not (memq (car b) '(quote lib)))
                           (or (and (memq (car b) params) #t) (exists applied? b))))])
       (keep! (if calls? 'inline 'fn) params body))]
    [(defview) (keep! 'view (caddr x) (expand-view x))]
    [(defmemo)
     ;; a memoized view's element is keyed by the view's name
     (let* ([params (caddr x)] [body (expand-body params (cons 'begin (cdddr x)))])
       (keep! 'view params
              (if (and (pair? body) (pair? (car body)) (eq? (caar body) 'lib) (pair? (cdr body)) (quoted? (cadr body)))
                  (cons (car body) (cons (list 'quote name) (cddr body)))
                  body)))]
    [(defevent)
     (let ([names (caddr x)])
       (when show-forms (for-each (lambda (arm) (pretty-print (list 'arm (cadr arm) (list-head (cddr arm) (- (length (cddr arm)) (length (arrow arm)))) ) (current-error-port))) (cdddr x)))
       (keep! 'fn names
              ;; each arm: its guard, if it has one, and its body
              (map (lambda (arm)
                     (let ([scope (append names (if (eq? (car arm) 'on) (filter binder? (cdr (cadr arm))) '()))])
                       (cons (and (eq? (car arm) 'on) (arm-guard arm) (expand-body scope (arm-guard arm)))
                             (expand-body scope (cons 'begin (arrow arm))))))
                   (cdddr x))))])
  (unless (eq? head 'view/run) (eval `(moi-form ,x ()) env)))

;; The app's own libraries, from its imports: (open tasks/card) is
;; tasks/card.moi beside it
(define (library-files source imports)
  (filter values
    (map (lambda (spec)
           (let* ([s (symbol->string (if (pair? spec) (cadr spec) spec))]
                  [s (let cut ([i 0]) (cond [(= i (string-length s)) s] [(char=? #\: (string-ref s i)) (substring s 0 i)] [else (cut (+ i 1))]))]
                  [dir (path-parent source)]
                  [file (string-append (if (string=? dir "") "" (string-append dir "/")) s ".moi")])
             (and (file-exists? file) file)))
         imports)))

(define (git . args)
  (let-values ([(to from err pid) (open-process-ports (string-append "git " (join args " ")) 'line (native-transcoder))])
    (let ([s (get-line from)]) (if (eof-object? s) "" s))))
;; Where the app was taken from: moi's commit, and for each file the last
;; of his commits to change it. main is his branch, as he has it.
(define (provenance files)
  (cons (string-append "From moi " (git "log -1 --format='%h (%cs)' main") ":")
        (map (lambda (f) (string-append "  " f ", last changed in " (git "log -1 --format='%h (%cs)' main --" f))) files)))

(define (zero t)
  (cond [(ends? t "[]") "[]"] [(ends? t "?") "none"]
        [(string=? t "int") "0"] [(string=? t "float") "0.0"] [(string=? t "string") "\"\""] [(string=? t "bool") "false"]
        [(hashtable-ref structs (string->symbol t) #f)
         => (lambda (fields) (string-append t " { " (join (map (lambda (f) (string-append (snake (car f)) ": " (zero (field-type (cdr f))))) fields) ", ") " }"))]
        [else (fail "a value of type " t " has no empty one yet")]))

(define (translate dir)
  (let* ([config (read-all (string-append dir "/port.inc"))]
         [get (lambda (k) (cond [(assq k config) => cadr] [else (fail dir "/port.inc has no " k)]))]
         [source (get 'source)] [module (get 'module)]
         [forms (read-moi source)])
    (unless (and (pair? forms) (pair? (car forms)) (eq? (caar forms) 'import)) (fail source ": no import header"))
    (load-manifest!)
    (hashtable-set! tags 'timer '("string" "int"))   ; (timer key count)
    (for-each (lambda (pair) (hashtable-set! types (car pair) (cadr pair))) (cond [(assq 'types config) => cdr] [else '()]))
    (let* ([files (library-files source (cdar forms))]
           ;; a library's forms: (library name (export ...) (import ...) form ...)
           [libraries (map (lambda (file)
                             (let ([lib (car (read-moi file))])
                               (make-env! file (cdr (cadddr lib)))
                               (for-each prepare! (cddddr lib))
                               (cddddr lib)))
                           files)]
           [run (or (find (lambda (x) (and (pair? x) (eq? (car x) 'view/run))) forms) (fail "no (view/run ...)"))]
           [path (string-append dir "/" module ".ae")])
      (make-env! source (cdar forms))
      ;; a record's defaults are in its library, once it has run
      (for-each (lambda (file) (invoke-library (cadr (car (read-moi file))))) files)
      (for-each prepare! (cdr forms))
      ;; the model's type is its first value's; the view is given the model,
      ;; and update the model and a message
      (for-each (lambda (name) (when (eq? (hashtable-ref kinds name #f) 'def)
                                 (discover (hashtable-ref bodies name #f) '())
                                 (hashtable-set! types name (type-of (hashtable-ref bodies name #f) '()))))
                (vector->list (hashtable-keys kinds)))
      (let* ([initial (if (pair? (cadr run)) (expand-body '() (cadr run)) (cadr run))]
             [update (caddr run)] [view (cadddr run)]
             [model (begin (discover initial '()) (type-of initial '()))]
             [arms (cdddr (find (lambda (x) (and (pair? x) (eq? (car x) 'defevent) (eq? (cadr x) update)))
                                (append (apply append libraries) forms)))]
             [look (lambda (model)
                     (hashtable-set! param-types view (list model))
                     (discover (hashtable-ref bodies view #f) (list (cons (car (hashtable-ref params-of view #f)) model))))])
        (unless (= 1 (length (hashtable-ref params-of view '()))) (fail "the view takes the model"))
        (look model)
        ;; a model that starts as #f is whatever update first makes it, or nothing
        (when (eq? initial #f)
          (let ([t (exists (lambda (arm prepared)
                             (let ([t (try (lambda () (type-of (cdr prepared) (arm-locals arm))))])
                               (and t (not (string=? t "bool")) t)))
                           arms (hashtable-ref bodies update #f))])
            (unless t (fail "the model starts as #f, and no arm of " update " says what else it is: say it in port.inc"))
            (set! model (string-append t "?"))
            (hashtable-clear! param-types)
            (look model)))
        (let ([names (hashtable-ref params-of update #f)])
          (hashtable-set! types (car names) model)
          (hashtable-set! types update model)
          (for-each
            (lambda (arm prepared)
              (when (and (eq? (car arm) 'on) (not (hashtable-ref tags (car (cadr arm)) #f)))
                (hashtable-set! tags (car (cadr arm)) (map (lambda (p) "int") (cdr (cadr arm)))))
              (let ([locals (append (arm-locals arm) (list (cons (car names) model) (cons (cadr names) "Msg")))])
                (when (car prepared) (discover (car prepared) locals))
                (discover (cdr prepared) locals)))
            arms
            (hashtable-ref bodies update #f)))
        ;; a computed value's type is its expression's, once the signals are known
        (for-each (lambda (name) (when (eq? (hashtable-ref kinds name #f) 'computed)
                                   (hashtable-set! types name (type-of (hashtable-ref bodies name #f) '()))))
                  (vector->list (hashtable-keys kinds)))
        (set! out (open-file-output-port path (file-options no-fail) 'block (native-transcoder)))
        (line 0 "// " source ", in Aether with aether-ui.")
        (line 0 "// Generated by tools/aether.ss from moi, then ports/aether's fixups.")
        (line 0 "// Do not edit: change the translator, port.inc or fixups.patch, and run")
        (line 0 "// ports/aether/port.sh again.")
        (for-each (lambda (l) (line 0 "// " l)) (provenance (cons source files)))
        (line 0 "//")
        (line 0 "// Copyright (c) 2026 Mohammadreza Hajianpour.")
        (line 0 "// MIT, as moi is: see LICENSE at the root of this tree.")
        (newline out)
        (line 0 "import moi_ui (*)")
        (line 0 "import moi_theme (space, type_size, radius)")
        (line 0 "import std.os (os_getenv)")
        (newline out)
        (let-values ([(names fields) (hashtable-entries structs)])
          (vector-for-each
            (lambda (name fields)
              (line 0 "struct " name " { "
                    (join (map (lambda (f) (string-append (snake (car f)) ": " (field-type (or (cdr f) (fail "no type for " name "'s " (car f) ": say it in port.inc"))))) fields) ", ")
                    " }")
              (newline out))
            names fields))
        (let* ([literal (or (number? initial) (string? initial) (boolean? initial))]
               [record (and (hashtable-ref structs (string->symbol model) #f) #t)]
               [held (if record "app_model!" "app_model")])
          ;; a module var starts as a constant, and a record has none: it is
          ;; an optional that main fills (GAPS.md)
          (line 0 "var app_model: " model (if record "?" "") " = " (cond [record "none"] [(and literal initial) (value initial '() 0)] [else (zero model)]))
          (newline out)
          (for-each (lambda (lib) (for-each emit-form lib)) libraries)
          (for-each emit-form (cdr forms))
          (line 0 "main() {")
          (for-each (lambda (form) (when (and (pair? form) (eq? (car form) 'def))
                                     (line 1 "app_" (snake (cadr form)) " = " (snake (cadr form)) "_value()")))
                    (append (apply append libraries) (cdr forms)))
          (unless literal (line 1 "app_model = " (value initial '() 1)))
          (line 1 "on_view() callback { " (snake view) "(" held ") }")
          (line 1 "on_message() callback |tag: string, n: int, s: string| { app_model = " (snake update) "(" held ", Msg { tag: tag, n: n, s: s }) }")
          (line 1 "taps = os_getenv(\"MOI_DUMP\")")
          (line 1 "if taps != null { dump(360, 640, taps) } else { run(" (str (get 'title)) ") }")
          (line 0 "}"))
        (close-port out)
        (display (string-append "aether: wrote " path "\n"))))))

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

;; A line an element: key, role, box, state, font size, corner radius, text
;; colour, name. Lengths to a hundredth.
(define (num v)
  (let* ([neg (< v 0)] [n (exact (floor (+ (* (abs (inexact v)) 100) .5)))] [whole (quotient n 100)] [frac (remainder n 100)])
    (string-append (if neg "-" "") (number->string whole)
      (cond [(zero? frac) ""]
            [(zero? (remainder frac 10)) (format ".~a" (quotient frac 10))]
            [(< frac 10) (format ".0~a" frac)]
            [else (format ".~a" frac)]))))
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
    (let* ([model (eval (cadr run) e)]
           [call (lambda (f . args) (apply (eval f e) args))]
           [show (lambda (m) (eval `(,(cadddr run) ',m) e))]
           [page (call 'screen:mount (show model) w h)]
           [key (lambda (n) (format "~a" (call 'tree:node-key n)))]
           ;; "key", or "ancestor/key" where a key is not the only one
           [named (lambda (spec)
                    (let* ([cut (let find ([i 0]) (cond [(= i (string-length spec)) #f] [(char=? #\/ (string-ref spec i)) i] [else (find (+ i 1))]))]
                           [above (and cut (substring spec 0 cut))] [name (if cut (substring spec (+ cut 1) (string-length spec)) spec)])
                      (let walk ([n (car (call 'tree:nodes page))] [under? (not above)])
                        (or (and under? (string=? name (key n)) n)
                            (exists (lambda (c) (walk c (or under? (string=? above (key n))))) (call 'tree:node-children n))))))])
      ;; each tap is his: a press and a release in the middle of the
      ;; control, the message that gives to his update, and his view of the
      ;; model it gives
      ;; each tap is his: a press and a release in the middle of the
      ;; control, the message that gives to his update, and his view of the
      ;; model it gives. key~v is his wheel, turned v steps over key;
      ;; key=text a tap on a field and text typed; key^enter a key, to
      ;; whatever has his keyboard; !key the message his timer key sends.
      (let* ([cut (lambda (spec c) (let find ([i 0]) (cond [(= i (string-length spec)) #f] [(char=? c (string-ref spec i)) i] [else (find (+ i 1))])))]
             [after (lambda (spec i) (substring spec (+ i 1) (string-length spec)))]
             ;; his update gives the model, or the model and the effects it asks for
             [step! (lambda (event)
                      (when event
                        (set! model (call-with-values (lambda () (eval `(,(caddr run) ',model ',event) e)) (lambda (m . effects) m)))))]
             [middle (lambda (name k)
                       (let* ([n (or (named name) (fail "no element " name))] [b (call 'tree:node-bounds n)])
                         (k (+ (call 'l:x b) (* .5 (call 'l:width b))) (+ (call 'l:y b) (* .5 (call 'l:height b))))))]
             [press (lambda (name)
                      (middle name (lambda (x y)
                        (call 'screen:send! page (list 'down x y 0))
                        (call 'screen:send! page (list 'up x y .08)))))])
        (for-each
          (lambda (spec)
            (cond
              [(char=? #\! (string-ref spec 0)) (step! (list 'timer (string->symbol (after spec 0)) 1))]
              [(cut spec #\~) => (lambda (i) (middle (substring spec 0 i) (lambda (x y) (call 'screen:send! page (list 'wheel (string->number (after spec i)) 0 x y)))))]
              [(cut spec #\=) => (lambda (i) (step! (press (substring spec 0 i))) (step! (call 'screen:send! page (list 'text (after spec i)))))]
              [(cut spec #\^) => (lambda (i) (step! (call 'screen:send! page (list 'key (string->symbol (after spec i))))))]
              [else (step! (press spec))])
            (call 'screen:render! page (show model) w h)
            ;; where his motion ends: the port has none, and is there at once
            (let settle ([n 0])
              (when (and (call 'screen:advance! page .05) (< n 2000)) (settle (+ n 1))))
            (call 'screen:render! page (show model) w h))
          taps))
      (for-each
        (lambda (n)
          (let* ([b (call 'tree:node-bounds n)] [name (call 'tree:node-name n)] [role (call 'tree:node-role n)])
            (display (join (list (key n) (format "~a" role)
                                 (num (call 'l:x b)) (num (call 'l:y b)) (num (call 'l:width b)) (num (call 'l:height b))
                                 (string-append
                                   (cond [(eq? role 'checkbox) (if (call 'tree:node-value n) "on" "off")]
                                         [(call 'tree:node-selected? n) "selected"]
                                         [else "-"])
                                   (if (call 'tree:node-enabled? n) "" "/disabled"))
                                 (num (call 'tree:node-font-size n)) (num (call 'tree:node-radius n))
                                 (number->string (call 'tree:node-text-color n))
                                 (if (string? name) name "")) " "))
            (newline)))
        (call 'tree:nodes page)))))

;; An app's own libraries (examples/tasks/tasks/card.moi) are compiled as
;; moi compiles them, beside the build
(define (with-app dir thunk)
  (let* ([config (read-all (string-append dir "/port.inc"))]
         [work (string-append dir "/build/moi")]
         [app (path-parent (cadr (assq 'source config)))])
    (system (string-append "mkdir -p " work "/lib"))
    (parameterize ([compile-file-message #f] [compile-imported-libraries #t]
                   [library-directories (list (cons "scheme" (string-append work "/lib"))
                                              (cons (if (string=? app "") "." app) (string-append work "/lib")))])
      (with-application-libraries work thunk))))

(let ([args (cdr (command-line))])
  (cond
    [(equal? args '("--theme")) (theme!)]
    [(and (>= (length args) 4) (string=? (car args) "--oracle"))
     (with-app (cadr args)
       (lambda () (oracle (cadr args) (string->number (caddr args)) (string->number (cadddr args))
                          (cddddr args))))]
    [(= 1 (length args)) (with-app (car args) (lambda () (translate (car args))))]
    ;; what the translator is given to say: each body as moi's macros and simplify leave it
    [(and (= 2 (length args)) (string=? (car args) "--forms"))
     (set! show-forms #t)
     (with-app (cadr args) (lambda () (translate (cadr args))))]
    [else (fail "usage: tools/aether.ss ports/aether/<app> | --theme | --oracle ports/aether/<app> W H [key ...]")]))
