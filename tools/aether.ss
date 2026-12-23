;; tools/aether.ss -- moi apps to Aether, on ports/aether's moi_ui.ae.
;;
;;   scheme --script tools/aether.ss ports/aether/<app>   write <app>/<module>.ae
;;   scheme --script tools/aether.ss --forms ports/aether/<app>   the same, and each body as it is given to say
;;   scheme --script tools/aether.ss --theme              write ports/aether/moi_theme.ae
;;   scheme --script tools/aether.ss --oracle ports/aether/<app>
;;                                  write <app>/build/oracle: the app, as a project that
;;                                  writes moi's own view of it, laid out, when moi builds
;;                                  and runs it (tools/aether/oracle.sls)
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
;; its name, and the wrapper that loads the libraries is dropped. Two locals
;; written alike, one inside the other (moi's macros have names of their
;; own), are two names here too: the inner is top_2 where the outer is top.
(define gens (make-hashtable symbol-hash eq?))       ; a generated name as written -> the symbol itself
(define (name-of s)
  (let ([n (string->symbol (symbol->string s))])
    (when (or (gensym? s) (uninterned-symbol? s)) (hashtable-set! gens n s))
    n))
(define (prim? x) (and (pair? x) (eq? (car x) '$primitive)))
;; moi/async's cancel stops work, moi/state's a timer: both are written cancel
(define work-cancel
  (let ([e (copy-environment (scheme-environment))])
    (eval '(import (prefix (moi private workers) w:)) e)
    (cadr (cadr (caddr (expand 'w:cancel e))))))   ; (begin <the libraries loaded> <its place>)
;; A record is called by its type's name in Aether, which starts with a
;; capital: a page the app makes is a Page
(define records (make-hashtable symbol-hash eq?))    ; page -> Page
(define (capital s) (let ([s (symbol->string s)]) (string->symbol (string-append (string (char-upcase (string-ref s 0))) (substring s 1 (string-length s))))))
(define (global n) (hashtable-ref records n n))
(define in-scope '())                                ; the locals around: a symbol and its name here
(define (plain-under vars k)
  (fluid-let ([in-scope
               (fold-left
                 (lambda (scope v)
                   (let* ([n (name-of v)]
                          [taken? (lambda (n) (exists (lambda (e) (and (eq? (cdr e) n) (not (eq? (car e) v)))) scope))])
                     (cons (cons v (if (taken? n) (let next ([i 2]) (let ([m (string->symbol (format "~a_~a" n i))]) (if (taken? m) (next (+ i 1)) m))) n))
                           scope)))
                 in-scope vars)])
    (k (map (lambda (v) (cdr (assq v in-scope))) vars))))
(define (plain x)
  (cond
    [(symbol? x) (cond [(assq x in-scope) => cdr] [else (name-of x)])]
    [(not (pair? x)) x]
    [(eq? (car x) 'quote) (list 'quote (let q ([d (cadr x)]) (cond [(symbol? d) (name-of d)] [(pair? d) (cons (q (car d)) (q (cdr d)))] [else d])))]
    [(prim? x) (caddr x)]
    [(and (prim? (car x)) (eq? (caddr (car x)) '$top-level-value))
     (let ([n (global (name-of (cadr (cadr x))))])
       (cond [(eq? (cadr (cadr x)) work-cancel) '(lib cancel-work)] [(= 3 (cadr (car x))) (list 'lib n)] [else n]))]
    [(and (eq? (car x) 'begin) (pair? (cdr x)) (pair? (cadr x)) (prim? (car (cadr x)))
          (eq? (caddr (car (cadr x))) '$invoke-library))
     (plain (cons 'begin (cddr x)))]
    [(and (eq? (car x) 'begin) (pair? (cdr x)) (null? (cddr x))) (plain (cadr x))]
    [(and (eq? (car x) 'lambda) (list? (cadr x)))
     (plain-under (cadr x) (lambda (names) `(lambda ,names ,@(map plain (cddr x)))))]
    [(eq? (car x) 'let)
     (let ([vals (map (lambda (b) (plain (cadr b))) (cadr x))])
       (plain-under (map car (cadr x)) (lambda (names) `(let ,(map list names vals) ,@(map plain (cddr x))))))]
    [(memq (car x) '(letrec letrec*))
     (plain-under (map car (cadr x))
       (lambda (names) `(,(car x) ,(map (lambda (n b) (list n (plain (cadr b)))) names (cadr x)) ,@(map plain (cddr x)))))]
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
(define kinds (make-hashtable symbol-hash eq?))      ; signal | computed | view | fn | event | command | def | inline | struct
(define params-of (make-hashtable symbol-hash eq?))  ; a function's parameters
(define bodies (make-hashtable symbol-hash eq?))     ; a function's body, simplified
(define param-types (make-hashtable symbol-hash eq?)); a function's parameters' types, once a call has said
(define structs (make-hashtable symbol-hash eq?))    ; a struct's fields: (name . type or #f) ...
;; moi_ui.ae's own, that an app reads the fields of: (canvas/insets ...), and
;; the bounds a viewport's view is given
(define runtime-structs
  '((Bounds (x . "float") (y . "float") (width . "float") (height . "float"))
    (Insets (left . "float") (top . "float") (right . "float") (bottom . "float") (supported? . "bool"))))
(define (fields-of t)
  (let ([n (string->symbol t)])
    (or (hashtable-ref structs n #f) (cond [(assq n runtime-structs) => cdr] [else (fail t " has no fields")]))))
;; A function that gives one signal or another, by what it is asked: written
;; as two, one that gives the signal's value and one that sets it
(define (cell-of? x)
  (cond [(symbol? x) (eq? (hashtable-ref kinds x #f) 'signal)]
        [(and (pair? x) (eq? (car x) 'if) (= 4 (length x))) (and (cell-of? (caddr x)) (cell-of? (cadddr x)))]
        [else #f]))
(define (cell-fn? x) (and (symbol? x) (eq? (hashtable-ref kinds x #f) 'fn) (cell-of? (hashtable-ref bodies x #f))))
(define accessors (make-hashtable symbol-hash eq?))  ; Task-id -> id
(define tags (make-hashtable symbol-hash eq?))       ; a message's tag -> the types of what it carries
(define results (make-hashtable symbol-hash eq?))    ; the key of work done off the thread -> the type of what it gives
(define arms-of (make-hashtable symbol-hash eq?))    ; a defevent's arms, as the app has them
(define sent #f)                                     ; the type of what goes through the app's channels
(define (elem t) (let ([n (string-length t)]) (if (and (> n 2) (string=? (substring t (- n 2) n) "[]")) (substring t 0 (- n 2)) (fail "not a list's type: " t))))

;; ---- the expansion, made what the app said: fields, records and the
;; app's own higher-order functions written out ----

(define show-forms #f)
(define counter 0)
(define (fresh base) (set! counter (+ counter 1)) (string->symbol (format "~a_~a" base counter)))
(define (loop? x) (and (pair? x) (eq? (car x) 'loop) (= 4 (length x)) (symbol? (cadr x)) (list? (caddr x))))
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
    ;; (loop name ((variable first) ...) body)
    [(loop? x)
     (append (apply append (map (lambda (b) (free (cadr b))) (caddr x)))
             (remp (lambda (v) (or (eq? v (cadr x)) (assq v (caddr x)))) (free (cdddr x))))]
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
    [(loop? x)
     (let ([vals (map (lambda (b) (subst (cadr b) env)) (caddr x))])
       (under (cons (cadr x) (map car (caddr x))) (cdddr x)
         (lambda (names body) `(loop ,(car names) ,(map list (cdr names) vals) ,@body))))]
    [else (cons (subst (car x) env) (subst (cdr x) env))]))
(define (uses name x) (length (filter (lambda (v) (eq? v name)) (free x))))
;; A value that is a loop when written, or a call, or makes something: not
;; to be said twice, nor moved into a loop
(define (heavy? x)
  (and (pair? x) (not (memq (car x) '(quote lib)))
       (or (memq (car x) '(lambda map filter reverse list append iota loop with-output-to-string))
           (member (car x) '((lib with-effects) (lib make-scope) (lib create)))
           (and (symbol? (car x)) (hashtable-ref kinds (car x) #f) #t)
           (exists heavy? x))))
(define (literal? x) (or (number? x) (string? x) (boolean? x) (and (pair? x) (eq? (car x) 'quote))))
(define (check? x)   ; a record's or a macro's own check of its argument, which the Aether type is
  (and (pair? x) (eq? (car x) 'if) (= 4 (length x)) (pair? (caddr x)) (memq (car (caddr x)) '(assertion-violation error)) #t))
;; A record field's default: what the function moi keeps for it gives
(define (default-of g)
  (let ([v ((#%$top-level-value g))])
    (cond [(null? v) '(quote ())] [(symbol? v) (list 'quote v)] [(or (number? v) (string? v) (boolean? v)) v] [else (fail "a default that is no literal: " v)])))
;; The name the app gave what p is: p is bound to it, perhaps by way of
;; another name of moi's making. The expander renames the app's names too,
;; and keeps how they are written; its own are g and a number.
(define (made? n)
  (let ([s (symbol->string n)])
    (and (> (string-length s) 1) (char=? #\g (string-ref s 0)) (for-all char-numeric? (cdr (string->list s))))))
(define (said p body)
  (and (made? p) (pair? body) (eq? (car body) 'let) (= 1 (length (cadr body))) (eq? (cadr (car (cadr body))) p)
       (let ([n (car (car (cadr body)))]) (if (made? n) (said n (caddr body)) n))))
;; (state/effects model [guard effect] ...), as its macro leaves it: the list
;; of effects, each under its guard, or #f for something else
(define (commands x env)
  (define (look v) (cond [(and (symbol? v) (assq v env)) => (lambda (e) (look (cdr e)))] [else v]))
  (cond
    [(equal? x '(quote ())) '()]
    [(symbol? x) (and (assq x env) (commands (look x) env))]
    [(and (pair? x) (eq? (car x) 'let)) (commands (caddr x) (append (map (lambda (b) (cons (car b) (cadr b))) (cadr x)) env))]
    [(and (pair? x) (eq? (car x) 'if) (= 4 (length x)) (pair? (caddr x)) (eq? (car (caddr x)) 'cons))
     (let ([effect (look (cadr (caddr x)))] [more (commands (caddr (caddr x)) env)])
       (and more (pair? effect) (eq? (car effect) 'if) (eq? (cadddr effect) #f)
            (cons `(if ,(look (cadr effect)) ,(caddr effect) (void)) more)))]
    [else #f]))
(define (lib-head? x name) (and (pair? x) (equal? (car x) (list 'lib name))))
(define (thunk? x) (and (pair? x) (eq? (car x) 'lambda) (null? (cadr x)) (= 3 (length x))))
;; (view/slide open? [x y curve] [x y curve] el), as its macro leaves it: the
;; element at the one place, or at the other and taking no input. The curves
;; it goes by are not kept: nothing here moves (README.md).
(define (slide-of x)
  (and (lib-head? x 'with) (= 4 (length x)) (equal? (caddr x) '(quote slide))
       (let ([shown (cadr x)])
         (and (pair? shown) (eq? (car shown) 'if) (lib-head? (caddr shown) 'enter-from) (lib-head? (cadddr shown) 'inert)
              (let ([here (list-ref (caddr shown) 4)] [there (caddr (caddr (cadddr shown)))])
                (and (lib-head? here 'offset) (lib-head? there 'offset) (equal? (cadddr here) (cadddr there))
                     `((lib slide) ,(cadr shown) ,(cadr here) ,(caddr here) ,(cadr there) ,(caddr there) ,(cadddr here))))))))
(define (simplify x)
  (cond
    [(not (pair? x)) x]
    ;; (let name ([i 0]) ... (name (+ i 1))), and do, which is one
    [(and (pair? (car x)) (eq? (caar x) 'letrec) (= 1 (length (cadr (car x)))) (eq? (caddr (car x)) (car (car (cadr (car x)))))
          (pair? (cadr (car (cadr (car x))))) (eq? (car (cadr (car (cadr (car x))))) 'lambda))
     (let ([name (caddr (car x))] [f (cadr (car (cadr (car x))))])
       `(loop ,name ,(map (lambda (v a) (list v (simplify a))) (cadr f) (cdr x)) ,(body-of (cddr f))))]
    [(loop? x) `(loop ,(cadr x) ,(map (lambda (b) (list (car b) (simplify (cadr b)))) (caddr x)) ,(simplify (cadddr x)))]
    ;; '(unit pages) is (list 'unit 'pages): a message that carries something
    [(and (eq? (car x) 'quote) (pair? (cadr x)) (list? (cadr x)) (pair? (cdr (cadr x))) (for-all (lambda (d) (or (symbol? d) (literal? d))) (cadr x)))
     (cons 'list (map (lambda (d) (if (symbol? d) (list 'quote d) d)) (cadr x)))]
    [(eq? (car x) 'quote) x]
    ;; a body's own (def ...)s, each seeing those before it, are lets one in another
    [(and (eq? (car x) 'letrec*) (pair? (cadr x)))
     (let ([b (car (cadr x))])
       (when (or (memq (car b) (free (cadr b))) (exists (lambda (later) (memq (car later) (free (cadr b)))) (cdr (cadr x))))
         (fail "a definition inside a function that uses itself, or one after it: " (car b)))
       (simplify `(let (,b) ,(if (null? (cdr (cadr x))) (body-of (cddr x)) `(letrec* ,(cdr (cadr x)) ,@(cddr x))))))]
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
                                  (and (lib-head? body 'slide) (eq? (list-ref body 6) (car b)))   ; the element itself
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
         [(and (pair? f) (eq? (car f) 'lib) (null? (cdr x)) (made? (cadr f)) (hashtable-ref gens (cadr f) #f))
          => default-of]
         [(and (symbol? f) (null? (cdr x)) (made? f) (hashtable-ref gens f #f)) => default-of]
         ;; (state/extend-effects [next (step ...)] body), as its macro leaves
         ;; it: next bound, its effects asked for first, then the body's own
         [(and (equal? f '(lib receive-update)) (= 3 (length x)) (thunk? (cadr x)) (pair? (caddr x)) (eq? (car (caddr x)) 'lambda) (= 2 (length (cadr (caddr x)))))
          (let* ([names (cadr (caddr x))] [body (caddr (caddr x))])
            (if (and (pair? body) (eq? (car body) 'values) (eq? (cadr body) (car names)))
                (caddr (cadr x))
                (simplify `(let ([,(car names) ,(caddr (cadr x))]) ,body))))]
         [(and (eq? f 'values) (= 3 (length x)) (commands (caddr x) '()))
          => (lambda (effects) `((lib with-effects) ,(cadr x) ,@effects))]
         [(slide-of x) => values]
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

;; (layout/y safe), a side of some bounds
(define (side? x) (and (pair? x) (member (car x) '((lib x) (lib y) (lib width) (lib height))) (= 2 (length x))))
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
         [(memq f '(for-all string=? zero? odd? even? member)) "bool"]
         [(memq f '(mod string-length char->integer)) "int"]
         [(memq f '(string-upcase with-output-to-string)) "string"]
         [(eq? f 'string-ref) "char"]
         [(equal? x '(void)) "void"]
         [(memq f '(display)) "void"]
         ;; what a loop gives, by the ways out of it: going round again gives nothing yet
         [(loop? x) (type-of (cadddr x) (append (map (lambda (b) (cons (car b) (type-of (cadr b) locals))) (caddr x)) locals))]
         ;; (car event), a message's tag
         [(and (eq? f 'car) (string=? (type-of (cadr x) locals) "Msg")) "string"]
         [(eq? f 'field)
          (let* ([t (type-of (cadr x) locals)] [fields (fields-of t)])
            (field-type (or (cdr (or (assq (caddr x) fields) (fail t " has no field " (caddr x)))) (fail "no type for " t "'s " (caddr x) ": say it in port.inc"))))]
         [(eq? f 'let) (type-of (caddr x) (append (map (lambda (b) (cons (car b) (type-of (cadr b) locals))) (cadr x)) locals))]
         [(eq? f 'begin) (type-of (car (last-pair x)) locals)]
         [(memq f '(format string-append number->string)) "string"]
         [(or (memq f '(+ - * add1 sub1 max min)) (equal? f '(lib clamp)))
          (if (exists (lambda (a) (string=? (type-of a locals) "float")) (cdr x)) "float" (type-of (cadr x) locals))]
         ;; moi's / is exact, and rarely whole
         [(eq? f '/) "float"]
         [(memq f '(= < > <= >= not eq? eqv? equal? null?)) "bool"]
         [(eq? f 'length) "int"]
         [(eq? f 'iota) "int[]"]
         [(eq? f 'list->vector) (type-of (cadr x) locals)]
         [(and (eq? f 'if) (try (lambda () (type-of (caddr x) locals)))) => values]
         [(eq? f 'if) (type-of (cadddr x) locals)]
         [(eq? f 'list)
          (if (and (pair? (cdr x)) (pair? (cadr x)) (eq? (car (cadr x)) 'quote) (symbol? (cadr (cadr x)))) "Msg"
              (string-append (type-of (cadr x) locals) "[]"))]
         [(memq f '(filter)) (type-of (caddr x) locals)]
         [(eq? f 'reverse) (type-of (cadr x) locals)]
         [(and (eq? f 'map) (pair? (cadr x)) (eq? (car (cadr x)) 'lambda))
          (string-append (type-of (caddr (cadr x)) (with-params (cadr (cadr x)) (list (elem (type-of (caddr x) locals))))) "[]")]
         [(equal? f '(lib get)) (type-of (cadr x) locals)]
         [(equal? f '(lib insets)) "Insets"]
         [(assoc f lib-types) => cdr]
         [(side? x) "float"]
         [(and (symbol? f) (hashtable-ref structs f #f)) (symbol->string f)]
         [(and (symbol? f) (eq? (hashtable-ref kinds f #f) 'event)) (event-type f)]
         [(and (symbol? f) (memq (hashtable-ref kinds f #f) '(fn)))
          (or (hashtable-ref types f #f)
              (let ([t (type-of (hashtable-ref bodies f #f)
                                (map cons (hashtable-ref params-of f #f)
                                     (or (hashtable-ref param-types f #f) (fail f " is never called: no types for what it takes"))))])
                (hashtable-set! types f t) t))]
         [else (fail "no type for " x)]))]
    [else (fail "no type for " x)]))

;; What moi_ui.ae's own words give
(define lib-types
  '(((lib keep-awake!) . "bool") ((lib grapheme-count) . "int") ((lib node-bounds) . "Bounds") ((lib measure-text) . "Bounds")
    ((lib marquee) . "float?") ((lib make-scope) . "Scope") ((lib create) . "Channel") ((lib send!) . "bool") ((lib cancelled?) . "bool")))
;; What a defevent gives: what the app says of it, or what the first of its
;; arms whose value can be told gives
(define (event-type f)
  (or (hashtable-ref types f #f)
      (let* ([names (hashtable-ref params-of f #f)]
             [around (map cons names (or (hashtable-ref param-types f #f) (fail f " is never called: no types for what it takes")))])
        (or (exists (lambda (arm prepared) (try (lambda () (type-of (cdr prepared) (append (arm-locals arm) around)))))
                    (hashtable-ref arms-of f #f) (hashtable-ref bodies f #f))
            (fail "no type for what " f " gives")))))

;; (state/event-fn :amount): the tag of the message a control's change makes
(define (change-of x) (and (lib-call? x 'event-fn) (= 2 (length x)) (quoted? (cadr x)) (cadr (cadr x))))

;; The types the app's values leave unsaid, from how the app uses them: a
;; record's fields from the records it makes, a function's parameters from
;; its calls, a message's parts from where it is made, what work and
;; channels carry from what is done and sent.
(define strict #f)   ; the second time through, when what can be told has been
(define (discover-arms f ts)
  (let* ([names (hashtable-ref params-of f #f)] [around (map cons names ts)])
    (for-each
      (lambda (arm prepared)
        (let ([tag (and (eq? (car arm) 'on) (car (cadr arm)))])
          (when (and strict tag (not (hashtable-ref tags tag #f)))
            (hashtable-set! tags tag (map (lambda (p) "int") (cdr (cadr arm))))))
        (let ([go (lambda ()
                    (let ([locals (append (arm-locals arm) around)])
                      (when (car prepared) (discover (car prepared) locals))
                      (discover (cdr prepared) locals)))])
          (if strict (go) (try go))))
      (hashtable-ref arms-of f #f) (hashtable-ref bodies f #f))))
(define (discover x locals)
  (define (each xs) (for-each (lambda (a) (discover a locals)) xs))
  (when (pair? x)
    (let ([f (car x)])
      (cond
        [(eq? f 'quote)
         (when (and (pair? (cadr x)) (symbol? (car (cadr x)))) (hashtable-set! tags (car (cadr x)) '()))]
        [(memq f '(lib field)) (void)]
        [(loop? x)
         (each (map cadr (caddr x)))
         (discover (cadddr x) (append (map (lambda (b) (cons (car b) (type-of (cadr b) locals))) (caddr x)) locals))]
        ;; a painter is given the element it paints, and a command its send!
        [(eq? f 'lambda) (discover (caddr x) locals)]
        [(equal? f '(lib paint)) (discover (caddr (cadr x)) (cons (cons (cadr (cadr (cadr x))) "int") locals)) (discover (caddr x) locals)]
        ;; the message work sends when it is done carries what it gave
        [(and (equal? f '(lib perform)) (quoted? (cadr x)) (pair? (caddr x)) (eq? (car (caddr x)) 'lambda))
         (discover (caddr (caddr x)) locals)
         (hashtable-set! results (cadr (cadr x)) (type-of (caddr (caddr x)) locals))]
        [(equal? f '(lib send!))
         (each (cdr x))
         (let ([t (type-of (caddr x) locals)])
           (when (and sent (not (string=? t sent))) (fail "the app's channels carry more than one type: " sent " and " t))
           (set! sent t))]
        ;; a message for each thing sent: what event-fn puts first, and it
        [(and (equal? f '(lib listen)) (lib-call? (cadddr x) 'event-fn) (quoted? (cadr (cadddr x))))
         (each (cddr (cadddr x)))
         (when sent
           (hashtable-set! tags (cadr (cadr (cadddr x))) (append (map (lambda (a) (type-of a locals)) (cddr (cadddr x))) (list sent))))
         (for-each (lambda (a) (discover a locals)) (cddddr x))]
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
        ;; what a slider's change carries is a value it can have
        [(and (equal? f '(lib slider)) (= 8 (length x)) (change-of (list-ref x 7)))
         => (lambda (tag)
              (each (list-head (cdr x) 6))
              (hashtable-set! tags tag (list (if (for-all (lambda (a) (string=? (type-of a locals) "int")) (list-head (list-tail x 3) 4)) "int" "float"))))]
        [(and (equal? f '(lib event-fn)) (quoted? (cadr x)))
         (unless (hashtable-ref tags (cadr (cadr x)) #f)
           (hashtable-set! tags (cadr (cadr x)) (append (map (lambda (a) (type-of a locals)) (cddr x)) '("string"))))]
        [(and (symbol? f) (eq? (hashtable-ref kinds f #f) 'event))
         (each (cdr x))
         (unless (hashtable-ref param-types f #f)
           (let ([ts (map (lambda (a) (type-of a locals)) (cdr x))])
             (hashtable-set! param-types f ts)
             (discover-arms f ts)))]
        [(and (symbol? f) (memq (hashtable-ref kinds f #f) '(fn view command)))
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
(define (escaped s) (apply string-append (map (lambda (c) (case c [(#\" #\\ #\$) (string #\\ c)] [(#\newline) "\\n"] [else (string c)])) (string->list s))))
(define (quoted-text s) (string-append "\"" (escaped s) "\""))
(define infix '((+ . "+") (- . "-") (* . "*") (= . "==") (< . "<") (> . ">") (<= . "<=") (>= . ">=")))
;; A signal or a value the app names is a module var, app_ before its name:
;; a program's module var takes over a local of the same name in every
;; module the program imports (GAPS.md), and aether-ui has locals called
;; items, model and the like.
(define (var-name x locals)
  (if (and (memq (hashtable-ref kinds x #f) '(signal def)) (not (assq x locals)))
      (string-append "app_" (snake x))
      (snake x)))
;; A record the app names is an optional that main fills, as the model is
(define (record-var? x locals)
  (and (not (assq x locals)) (eq? (hashtable-ref kinds x #f) 'def) (let ([t (hashtable-ref types x #f)]) (and t (hashtable-ref structs (string->symbol t) #f) #t))))
;; A name whose value may be moi's #f: an Aether optional
(define (optional? x locals)
  (cond [(symbol? x)
         (let ([t (cond [(assq x locals) => cdr] [else (hashtable-ref types x #f)])])
           (and t (ends? t "?")))]
        [(and (pair? x) (eq? (car x) 'field)) (let ([t (try (lambda () (type-of x locals)))]) (and t (ends? t "?")))]
        [else #f]))
;; The optional's type, where a value may be nothing
(define (may-be-nothing x locals)
  (and (or (optional? x locals) (and (pair? x) (or (lib-head? x 'marquee) (and (eq? (car x) 'if) (eq? (cadddr x) #f)))))
       (let ([t (try (lambda () (type-of x locals)))]) (and t (ends? t "?") t))))
;; Where display writes: the string being built
(define sink #f)
;; The scope of channel work the code being written runs in: what moi-channels
;; keeps for each thread, and is handed on here as an argument
(define scope #f)
(define (needs-scope? f)
  (let look ([f f] [seen '()])
    (and (not (memq f seen)) (memq (hashtable-ref kinds f #f) '(fn))
         (let find ([x (hashtable-ref bodies f #f)])
           (and (pair? x)
                (or (member x '(((lib cancelled?)))) (lib-head? x 'send!)
                    (and (symbol? (car x)) (look (car x) (cons f seen)))
                    (exists find x))
                #t)))))
;; A part of a message, by its type: how it is put in, and how it is read
(define (part x locals depth)
  (let ([t (type-of x locals)] [v (value x locals depth)])
    (cond [(assoc t '(("int" . "int_part") ("float" . "float_part") ("string" . "text_part") ("bool" . "bool_part") ("string[]" . "texts_part")))
           => (lambda (e) (string-append (cdr e) "(" v ")"))]
          [else (no x)])))
(define (part-read t) (cond [(string=? t "int") ".n"] [(string=? t "float") ".f"] [(string=? t "string") ".s"] [(string=? t "bool") ".n != 0"] [else #f]))
(define (message tag parts locals depth)
  (let ([tag (str (symbol->string tag))])
    (cond [(null? parts) (string-append "msg(" tag ")")]
          [(and (null? (cdr parts)) (string=? (type-of (car parts) locals) "int")) (string-append "msg_n(" tag ", " (value (car parts) locals depth) ")")]
          [(and (null? (cdr parts)) (string=? (type-of (car parts) locals) "string")) (string-append "msg_s(" tag ", " (value (car parts) locals depth) ")")]
          [else (string-append "msg_of(" tag ", [" (join (map (lambda (p) (part p locals depth)) parts) ", ") "])")])))
;; An optional as it is, not taken to be there
(define (raw x locals depth)
  (if (or (symbol? x) (not (eq? (car x) 'field))) (if (symbol? x) (var-name x locals) (value x locals depth)) (string-append (value (cadr x) locals depth) "." (snake (caddr x)))))
;; A value where a type is wanted: #f where it may be nothing is none, an
;; optional goes as it is, '() is no elements
(define (value-as x t locals depth)
  (cond [(and (string=? t "float") (integer? x) (exact? x)) (float x)]
        [(and (string=? t "float") (string=? (type-of x locals) "int"))
         (string-append (if (symbol? x) (value x locals depth) (string-append "(" (value x locals depth) ")")) " as float")]
        [(and (eq? x #f) (ends? t "?")) "none"]
        [(and (ends? t "?") (optional? x locals)) (raw x locals depth)]
        [(equal? x '(quote ())) "[]"]
        [else (value x locals depth)]))
;; A test: an optional is true when it is there
(define (truth x locals depth)
  (cond [(optional? x locals) (string-append (raw x locals depth) " != none")]
        [(and (pair? x) (eq? (car x) 'not) (optional? (cadr x) locals)) (string-append (raw (cadr x) locals depth) " == none")]
        [(and (pair? x) (eq? (car x) 'if) (= 4 (length x)) (eq? (cadddr x) #f)) (both x locals depth)]
        [else (value x locals depth)]))
;; (and a b), as a test
(define (both x locals depth)
  (define (side a)
    (let ([text (truth a locals depth)])
      (if (and (pair? a) (eq? (car a) 'or-else) (not (may-be-nothing (cadr a) locals))) (string-append "(" text ")") text)))
  (string-append (side (cadr x)) " && " (side (caddr x))))
;; An operand of an infix operator, in brackets where Aether would take it
;; apart otherwise: one that binds no tighter, on the right, or looser
(define (rank op) (case op [(* /) 3] [(+ - add1 sub1) 2] [(= < > <= >= eq? eqv? equal? string=?) 1] [(if or-else) 0] [else 4]))
(define (operand x op right? t locals depth)
  (let* ([text (value-as x t locals depth)]
         [mine (cond [(not (pair? x)) 4]
                     [(and (eq? (car x) 'or-else) (may-be-nothing (cadr x) locals)) 4]   ; in brackets already
                     [(symbol? (car x)) (rank (car x))] [else 4])])
    (if (or (ends? text " as float") (< mine (rank op)) (and right? (= mine (rank op)) (not (memq op '(+ and))))
            (and right? (eq? op '+) (= mine 1)))
        (string-append "(" text ")") text)))
;; The names bound so far in the function being written, and their types. A
;; name has one type in the whole of an Aether function, wherever it is
;; bound, so one bound again as another type goes by another name.
(define bound '())
(define (own-name name t)
  (let ([before (assq name bound)])
    (cond [(not before) (set! bound (cons (cons name t) bound)) name]
          [(string=? (cdr before) t) name]
          [else (let next ([i 2])
                  (let* ([n (string->symbol (format "~a_~a" name i))] [before (assq n bound)])
                    (if (and before (not (string=? (cdr before) t))) (next (+ i 1)) (own-name n t))))])))
;; A let's names, written, and its body, to be written after them
(define (bind x locals depth)
  (let loop ([bs (cadr x)] [locals locals] [body (caddr x)])
    (if (null? bs) (values locals body)
        (let* ([b (car bs)] [t (type-of (cadr b) locals)] [n (own-name (car b) t)]
               [text (value (cadr b) locals depth (snake n))])
          (unless (string=? text (snake n)) (line depth (snake n) " = " text))
          (loop (cdr bs) (cons (cons n t) locals) (if (eq? n (car b)) body (subst body (list (cons (car b) n)))))))))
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
       [(string? x) (quoted-text x)]
       [(boolean? x) (if x "true" "false")]
       [(number? x) (number->string x)]
       [(symbol? x)
        (cond
          [(and (eq? (hashtable-ref kinds x #f) 'computed) (not (assq x locals))) (string-append (snake x) "()")]
          ;; a value that may be #f is an optional: here it is taken to be there
          [(optional? x locals) (string-append (var-name x locals) "!")]
          [(record-var? x locals) (string-append (var-name x locals) "!")]
          [else (var-name x locals)])]
       [(not (pair? x)) (string-append "/* untranslated: " (str x) " */")]
       [(and (eq? (car x) 'quote) (symbol? (cadr x))) (str (symbol->string (cadr x)))]
       ;; a message: '(reverse-order), (list :toggle id)
       [(and (eq? (car x) 'quote) (pair? (cadr x)) (symbol? (car (cadr x))) (null? (cdr (cadr x))))
        (string-append "msg(" (str (symbol->string (car (cadr x)))) ")")]
       [(and (eq? (car x) 'list) (pair? (cdr x)) (pair? (cadr x)) (eq? (car (cadr x)) 'quote) (symbol? (cadr (cadr x))))
        (message (cadr (cadr x)) (cddr x) locals depth)]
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
        (if (may-be-nothing (cadr x) locals)
            (let* ([t (may-be-nothing (cadr x) locals)] [t (substring t 0 (- (string-length t) 1))]
                   [a (if (optional? (cadr x) locals) (raw (cadr x) locals depth) (v (cadr x)))])
              (string-append "(" a " ?? " (value-as (caddr x) t locals depth) ")"))
            (string-append (v (cadr x)) " || " (v (caddr x))))]
       [(and (eq? (car x) 'for-all) (eq? (cadr x) 'char-whitespace?) (pair? (caddr x)) (eq? (car (caddr x)) 'string->list))
        (string-append "blank(" (v (cadr (caddr x))) ")")]
       [(and (eq? (car x) 'string=?) (= 3 (length x))) (string-append (v (cadr x)) " == " (v (caddr x)))]
       ;; (and a b), where b may be nothing: an optional
       [(and (eq? (car x) 'if) (= 4 (length x)) (eq? (cadddr x) #f) (may-be-nothing (caddr x) locals))
        => (lambda (t)
             (let* ([r (or into (temp))] [test (truth (cadr x) locals depth)] [b (capture (lambda () (raw (caddr x) locals (+ depth 1))))])
               (line depth "let " r ": " t " = none")
               (line depth "if " test " {")
               (display (car b) out) (line (+ depth 1) r " = " (cdr b))
               (line depth "}")
               r))]
       [(and (eq? (car x) 'if) (= 4 (length x)) (eq? (cadddr x) #f)) (both x locals depth)]
       [(and (memq (car x) '(zero? odd? even?)) (= 2 (length x)))
        (let ([a (operand (cadr x) (if (eq? (car x) 'zero?) '= '*) #f (type-of (cadr x) locals) locals depth)])
          (case (car x) [(zero?) (string-append a " == 0")] [(odd?) (string-append a " % 2 != 0")] [else (string-append a " % 2 == 0")]))]
       [(and (eq? (car x) 'mod) (= 3 (length x))) (string-append "imod(" (v (cadr x)) ", " (v (caddr x)) ")")]
       ;; what case asks: is it one of these
       [(and (eq? (car x) 'member) (pair? (caddr x)) (eq? (car (caddr x)) 'quote) (for-all symbol? (cadr (caddr x))))
        (let ([a (v (cadr x))])
          (join (map (lambda (s) (string-append a " == " (str (symbol->string s)))) (cadr (caddr x))) " || "))]
       [(and (eq? (car x) 'member) (lib-head? (caddr x) 'list)) (no x)]
       [(eq? (car x) 'string-length) (string-append "char_count(" (v (cadr x)) ")")]
       [(and (eq? (car x) 'char->integer) (pair? (cadr x)) (eq? (car (cadr x)) 'string-ref))
        (string-append "char_code(" (v (cadr (cadr x))) ", " (v (caddr (cadr x))) ")")]
       ;; std.string's to_upper knows A to Z only, so it is asked for nothing else
       [(and (eq? (car x) 'string-upcase) (pair? (cadr x)) (eq? (car (cadr x)) 'format) (string? (cadr (cadr x)))
             (for-all (lambda (c) (char<? c #\x80)) (string->list (cadr (cadr x))))
             (for-all (lambda (a) (string=? (type-of a locals) "int")) (cddr (cadr x))))
        (string-append "string_to_upper(" (v (cadr x)) ")")]
       ;; what is displayed is put on the end of a string
       [(and (eq? (car x) 'with-output-to-string) (thunk? (cadr x)))
        (let ([r (or into (temp))])
          (line depth r " = \"\"")
          (fluid-let ([sink r]) (effect depth (caddr (cadr x)) locals))
          r)]
       [(and (eq? (car x) 'car) (string=? (type-of (cadr x) locals) "Msg")) (string-append (v (cadr x)) ".tag")]
       [(eq? (car x) 'let)
        (let-values ([(locals body) (bind x locals depth)]) (value body locals depth into))]
       [(and (eq? (car x) 'format) (string? (cadr x)))
        (let loop ([cs (string->list (cadr x))] [args (cddr x)] [acc '()])
          (cond
            [(null? cs) (string-append "\"" (apply string-append (reverse acc)) "\"")]
            [(and (char=? (car cs) #\~) (pair? (cdr cs)) (memv (cadr cs) '(#\a #\s #\d)) (pair? args))
             (loop (cddr cs) (cdr args) (cons (string-append "${" (v (car args)) "}") acc))]
            ;; ~4,'0x: in hex, four wide, with noughts before
            [(and (char=? (car cs) #\~) (> (length cs) 5) (char-numeric? (cadr cs)) (equal? (list-head (cddr cs) 4) '(#\, #\' #\0 #\x)) (pair? args))
             (loop (list-tail cs 6) (cdr args) (cons (string-append "${hex(" (v (car args)) ", " (string (cadr cs)) ")}") acc))]
            [else (loop (cdr cs) args (cons (escaped (string (car cs))) acc))]))]
       [(and (eq? (car x) 'number->string) (= 2 (length x))) (string-append "\"${" (v (cadr x)) "}\"")]
       [(eq? (car x) 'string-append)
        (string-append "\"" (apply string-append (map (lambda (a) (if (string? a) (escaped a) (string-append "${" (v a) "}"))) (cdr x))) "\"")]
       [(and (assq (car x) infix) (or (= 3 (length x)) (and (memq (car x) '(+ - *)) (> (length x) 3))))
        (let ([t (if (exists (lambda (a) (string=? (type-of a locals) "float")) (cdr x)) "float" "int")])
          (join (cons (operand (cadr x) (car x) #f t locals depth) (map (lambda (a) (operand a (car x) #t t locals depth)) (cddr x)))
                (string-append " " (cdr (assq (car x) infix)) " ")))]
       [(and (eq? (car x) '/) (= 3 (length x)))
        (string-append (operand (cadr x) '/ #f "float" locals depth) " / " (operand (caddr x) '/ #t "float" locals depth))]
       [(and (equal? (car x) '(lib clamp)) (= 4 (length x)) (string=? (type-of x locals) "float"))
        (string-append "fclamp(" (join (map (lambda (a) (value-as a "float" locals depth)) (cdr x)) ", ") ")")]
       [(and (lib-head? x 'grapheme-count) (= 2 (length x))) (string-append "grapheme_count(" (v (cadr x)) ")")]
       [(and (lib-head? x 'node-bounds) (= 2 (length x))) (string-append "node_bounds(" (v (cadr x)) ")")]
       [(and (lib-head? x 'measure-text) (= 3 (length x))) (string-append "measure_text(" (value-as (cadr x) "float" locals depth) ", " (v (caddr x)) ")")]
       [(and (lib-head? x 'marquee) (= 3 (length x))) (string-append "marquee(" (v (cadr x)) ", " (value-as (caddr x) "float" locals depth) ")")]
       ;; moi-channels: what sends is told by the scope it runs in when to stop
       [(equal? x '((lib make-scope))) "make_scope()"]
       [(and (lib-head? x 'create) (= 2 (length x)) (integer? (cadr x)) (> (cadr x) 0)) (string-append "channel(" (v (cadr x)) ")")]
       [(and (equal? x '((lib cancelled?))) scope) (string-append "scope_cancelled(" scope ")")]
       [(and (lib-head? x 'send!) (= 3 (length x)) scope)
        (string-append "channel_send(" (v (cadr x)) ", " (part (caddr x) locals depth) ", " scope ")")]
       ;; (eq? #t x), of what is true or not
       [(and (eq? (car x) 'eq?) (= 3 (length x)) (eq? (cadr x) #t) (string=? (type-of (caddr x) locals) "bool")) (v (caddr x))]
       [(and (memq (car x) '(max min)) (= 3 (length x)))
        (let ([t (type-of x locals)])
          (string-append (if (string=? t "float") "f" "i") (symbol->string (car x)) "("
            (value-as (cadr x) t locals depth) ", " (value-as (caddr x) t locals depth) ")"))]
       [(side? x) (string-append (v (cadr x)) "." (symbol->string (cadr (car x))))]
       [(and (equal? (car x) '(lib insets)) (quoted? (cadr x))) (string-append "insets(" (word (cadr x)) ")")]
       [(and (equal? (car x) '(lib keep-awake!)) (quoted? (cadr x))) (string-append "keep_awake(" (word (cadr x)) ", " (v (caddr x)) ")")]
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
       [(eq? (car x) 'not) (let ([a (v (cadr x))]) (if (and (pair? (cadr x)) (not (lib-call? (cadr x) 'get))) (if (eq? (car (cadr x)) 'field) (string-append "!" a) (string-append "!(" a ")")) (string-append "!" a)))]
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
       [(and (symbol? (car x)) (memq (hashtable-ref kinds (car x) #f) '(fn event command view computed)) (or scope (not (needs-scope? (car x)))))
        (string-append (snake (car x)) "(" (join (append (map v (cdr x)) (if (needs-scope? (car x)) (list scope) '())) ", ") ")")]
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
           [(and (not (number? x)) (not (lib-call? x 'flex)) (try (lambda () (type-of x locals)))) => (lambda (t) (string-append "fixed(" (value-as x "float" locals depth) ")"))]
           [(number? x) (string-append "fixed(" (float x) ")")]
           [(and (lib-call? x 'flex) (for-all (lambda (a) (or (number? a) (not a))) (cdr x)))
            (let ([a (cdr x)])
              (string-append "flex(" (float (car a)) ", " (if (pair? (cdr a)) (float (cadr a)) "0.0") ", "
                             (if (and (pair? (cdr a)) (caddr a)) (float (caddr a)) "-1.0") ")"))]
           [else (no x)])]
    [(member role '("x" "y" "dx" "dy" "low" "high" "step" "fraction")) (value-as x "float" locals depth)]
    [(string=? role "value") (value-as x "float" locals depth)]
    [(string=? role "group") (if x (if (quoted? x) (word x) (no x)) 'none)]
    ;; down the page is what a scroll view does here
    [(string=? role "axis") (if (equal? x '(quote vertical)) 'none (no x))]
    [(member role '("horizontal" "vertical")) (if (quoted? x) (word x) (no x))]
    [(string=? role "theme") (theme-named x locals depth)]
    ;; the message a change makes, less the value it is given: (state/event-fn :amount)
    [(member role '("change" "on-change"))
     (if (and (lib-call? x 'event-fn) (quoted? (cadr x))) (message (cadr (cadr x)) (cddr x) locals depth) (no x))]
    [(member role '("name" "message" "flag" "checked?" "text" "pending?" "submit")) (v)]
    [(string=? role "kind") (if (quoted? x) (word x) (no x))]
    [(string=? role "errors") (value-as x "FieldError[]" locals depth)]
    [(string=? role "attempt") (if (optional? x locals) (string-append "(" (raw x locals depth) " ?? 0)") (v))]
    [(string=? role "action") (if x (no x) 'none)]
    [else (no x)]))
;; A theme by its name: one of the two moi_theme.ae has, or one or the other
(define (theme-named x locals depth)
  (cond [(member x '((lib night) (lib day))) (str (symbol->string (cadr x)))]
        [(and (pair? x) (eq? (car x) 'if) (= 4 (length x)))
         (string-append "if " (truth (cadr x) locals depth) " { " (theme-named (caddr x) locals depth) " } else { " (theme-named (cadddr x) locals depth) " }")]
        [else (no x)]))
;; What moi_ui.ae calls a constructor: its name, but where Aether has that
;; word for its own
(define (builder name) (if (eq? name 'switch) "switch_button" (snake name)))
;; moi_ui.ae's words so far
(define known '(inset surface column row scroll-view spacer label button icon-button checkmark
                size keyed selected typography corner-radius transition
                content-padding scroll-indicators live-region
                form field checkbox status disabled
                stack at offset themed type-style switch radio slider progress-bar))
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
                      [call (string-append (builder name) "(" (join (reverse vals) ", ") ")")])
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
    ;; (view/slide open? [x y curve] [x y curve] el)
    [(and (lib-head? x 'slide) (= 7 (length x)))
     (line depth "slide(" (truth (cadr x) locals depth) ", " (join (map (lambda (a) (value-as a "float" locals depth)) (list-head (cddr x) 4)) ", ") ") {")
     (element (+ depth 1) (list-ref x 6) locals)
     (line depth "}")]
    ;; (view/paint (fn [tree node] ...) el): el, drawn by that. It is held for
    ;; the element made next, as any wrapper's word is: a call has one block.
    [(and (lib-head? x 'paint) (= 3 (length x)) (pair? (cadr x)) (eq? (car (cadr x)) 'lambda) (= 2 (length (cadr (cadr x)))))
     (let* ([given (cadr (cadr (cadr x)))] [node (if (made? given) 'node given)])
       (line depth "painted() callback |" (snake node) ": int| {")
       (painting (+ depth 1) (if (eq? node given) (caddr (cadr x)) (subst (caddr (cadr x)) (list (cons given node)))) (cons (cons node "int") locals))
       (line depth "}")
       (element depth (caddr x) locals))]
    [(and (pair? x) (pair? (car x)) (eq? (caar x) 'lib) (hashtable-ref ctors (cadar x) #f))
     (construct (cadar x) (cdr x) #f)]
    ;; (apply constructor argument ... children)
    [(and (pair? x) (eq? (car x) 'apply) (pair? (cadr x)) (eq? (car (cadr x)) 'lib) (hashtable-ref ctors (cadr (cadr x)) #f))
     (let* ([args (reverse (cddr x))]) (construct (cadr (cadr x)) (reverse (cdr args)) (car args)))]
    [(and (pair? x) (symbol? (car x)) (memq (hashtable-ref kinds (car x) #f) '(view)))
     (line depth (value x locals depth))]
    [(and (pair? x) (eq? (car x) 'let))
     (let-values ([(locals body) (bind x locals depth)]) (element depth body locals))]
    ;; what a view does before its element
    [(and (pair? x) (eq? (car x) 'begin))
     (let loop ([xs (cdr x)])
       (if (null? (cdr xs)) (element depth (car xs) locals)
           (begin (effect depth (car xs) locals) (loop (cdr xs)))))]
    [(and (pair? x) (eq? (car x) 'if) (= 4 (length x)))
     (line depth "if " (truth (cadr x) locals depth) " {") (element (+ depth 1) (caddr x) locals)
     (unless (equal? (cadddr x) '(void)) (line depth "} else {") (element (+ depth 1) (cadddr x) locals))
     (line depth "}")]
    [else (untranslated depth x)]))

;; What a painter draws: moi/canvas's words
(define (painting depth x locals)
  (define (color c) (if (and (integer? c) (exact? c)) (string-append "0x" (string-downcase (number->string c 16))) (no c)))
  (cond
    [(and (pair? x) (eq? (car x) 'let)) (let-values ([(locals body) (bind x locals depth)]) (painting depth body locals))]
    [(and (pair? x) (eq? (car x) 'begin)) (for-each (lambda (e) (painting depth e locals)) (cdr x))]
    [(and (lib-head? x 'clip) (= 3 (length x)) (thunk? (caddr x)))
     (line depth "canvas_clip(" (value (cadr x) locals depth) ")")
     (painting depth (caddr (caddr x)) locals)
     (line depth "canvas_unclip()")]
    [(and (lib-head? x 'label) (= 6 (length x)))
     (let ([args (map (lambda (a) (value-as a "float" locals depth)) (list-head (cdr x) 3))])
       (line depth "canvas_label(" (join args ", ") ", " (color (list-ref x 4)) ", " (value (list-ref x 5) locals depth) ")"))]
    [else (untranslated depth x)]))

;; What an update's arm does before its result
(define (effect depth x locals)
  (cond
    ;; (reactive/update! signal f) sets it to f of what it holds
    [(and (pair? x) (equal? (car x) '(lib update!)) (= 3 (length x))
          (or (memq (caddr x) '(add1 sub1 not)) (and (pair? (caddr x)) (eq? (car (caddr x)) 'lambda))))
     (effect depth `((lib set-value!) ,(cadr x) ,(simplify (list (caddr x) (cadr x)))) locals)]
    [(and (pair? x) (equal? (car x) '(lib set-value!)) (symbol? (cadr x)))
     (line depth (var-name (cadr x) locals) " = " (value (caddr x) locals depth))]
    [(and (pair? x) (equal? (car x) '(lib set-value!)) (pair? (cadr x)) (cell-fn? (car (cadr x))))
     (let ([to (value (caddr x) locals depth)])
       (line depth (snake (car (cadr x))) "_set(" (join (append (map (lambda (a) (value a locals depth)) (cdr (cadr x))) (list to)) ", ") ")"))]
    [(and (pair? x) (eq? (car x) 'let))
     (let-values ([(locals body) (bind x locals depth)]) (effect depth body locals))]
    [(and (pair? x) (eq? (car x) 'begin)) (for-each (lambda (e) (effect depth e locals)) (cdr x))]
    [(and (pair? x) (eq? (car x) 'if) (= 4 (length x)))
     (line depth "if " (truth (cadr x) locals depth) " {")
     (effect (+ depth 1) (caddr x) locals)
     (unless (equal? (cadddr x) '(void)) (line depth "} else {") (effect (+ depth 1) (cadddr x) locals))
     (line depth "}")]
    [(equal? x '(void)) (void)]
    [(and (lib-call? x 'system-bars!) (= 3 (length x)))
     (line depth "system_bars(" (value (cadr x) locals depth) ", " (value (caddr x) locals depth) ")")]
    ;; (state/after key seconds), every, cancel
    [(loop? x) (loop-lines depth x locals #f)]
    [(and (pair? x) (eq? (car x) 'display) (= 2 (length x)) sink)
     (line depth sink " = \"${" sink "}" (if (string? (cadr x)) (escaped (cadr x)) (string-append "${" (value (cadr x) locals depth) "}")) "\"")]
    ;; (async/perform key (fn [report stopped?] ...)): done off the thread the
    ;; app is on. What it reports on the way, a time limit and a lane are not
    ;; here yet.
    [(and (lib-head? x 'perform) (= 5 (length x)) (quoted? (cadr x)) (not (cadddr x)) (not (list-ref x 4))
          (let ([f (caddr x)]) (and (pair? f) (eq? (car f) 'lambda) (= 2 (length (cadr f))) (not (exists (lambda (n) (memq n (free (caddr f)))) (cadr f))))))
     (line depth "perform(" (word (cadr x)) ") callback {")
     (let ([given (part (caddr (caddr x)) locals (+ depth 1))]) (line (+ depth 1) "return " given))
     (line depth "}")]
    [(and (lib-head? x 'cancel-work) (= 2 (length x)) (quoted? (cadr x))) (line depth "cancel_work(" (word (cadr x)) ")")]
    ;; ((inbox/listen key channel event-fn stop) send!)
    [(and (pair? x) (lib-head? (car x) 'listen) (= 5 (length (car x))) (= 2 (length x)) (eq? (cadr x) 'send!)
          (let ([l (car x)]) (and (quoted? (cadr l)) (lib-call? (cadddr l) 'event-fn) (quoted? (cadr (cadddr l))) (thunk? (list-ref l 4)))))
     (let ([l (car x)])
       (line depth "listen(" (word (cadr l)) ", " (value (caddr l) locals depth) ", " (message (cadr (cadr (cadddr l))) (cddr (cadddr l)) locals depth) ") callback {")
       (effect (+ depth 1) (caddr (list-ref l 4)) locals)
       (line depth "}"))]
    [(and (lib-head? x 'shutdown!) (= 2 (length x))) (line depth "scope_shutdown(" (value (cadr x) locals depth) ")")]
    ;; (channels/spawn scope body ...): a thread of its own
    [(and (lib-head? x 'launch) (= 4 (length x)) (thunk? (caddr x)) (eq? (cadddr x) 'void))
     (let ([in (value (cadr x) locals depth)])
       (line depth "scope_spawn(" in ") callback {")
       (fluid-let ([scope in]) (effect (+ depth 1) (caddr (caddr x)) locals))
       (line depth "}"))]
    ;; a command of the app's own, or a function that gives nothing
    [(and (pair? x) (symbol? (car x))
          (or (eq? (hashtable-ref kinds (car x) #f) 'command)
              (and (eq? (hashtable-ref kinds (car x) #f) 'fn) (equal? (try (lambda () (type-of x locals))) "void"))))
     (line depth (value x locals depth))]
    [(and (pair? x) (member (car x) '((lib after) (lib every))) (quoted? (cadr x)))
     (line depth (cadr (car x)) "_timer(" (word (cadr x)) ", " (float (caddr x)) ")")]
    [(and (pair? x) (equal? (car x) '(lib cancel)) (quoted? (cadr x)))
     (line depth "cancel_timer(" (word (cadr x)) ")")]
    [else (untranslated depth x)]))
(define (loops? x) (and (pair? x) (not (eq? (car x) 'quote)) (or (loop? x) (exists loops? x))))
;; A test's opposite
(define (unless-text x locals depth)
  (cond [(and (pair? x) (eq? (car x) 'not)) (truth (cadr x) locals depth)]
        [(symbol? x) (truth `(not ,x) locals depth)]
        [else (string-append "!(" (truth x locals depth) ")")]))
;; (loop name ((i 0) ...) body): the variables, and body for as long as it
;; goes round by calling name. t is the type of what the function it ends
;; gives, or #f where nothing is wanted and it is only left.
(define (loop-lines depth x locals t)
  (let*-values ([(locals body) (bind (list 'let (caddr x) (cadddr x)) locals depth)])
    (let* ([name (cadr x)] [vars (map car (list-head locals (length (caddr x))))] [vars (reverse vars)])
      (define (again? x) (and (pair? x) (eq? (car x) name)))
      (define (round? x) (and (pair? x) (not (eq? (car x) 'quote)) (or (again? x) (exists round? x))))
      (define (leave depth x locals)
        (if t (result depth x locals t)
            (begin (effect depth x locals) (line depth "break"))))
      (define (turn depth x locals)
        (cond
          [(again? x)
           ;; all are worked out from what they were: one that needs another
           ;; already given its next is worked out before
           (let* ([next (filter (lambda (e) (not (eq? (car e) (cdr e)))) (map cons vars (cdr x)))]
                  [texts (let loop ([es next] [before '()])
                           (if (null? es) '()
                               (let* ([e (car es)] [early? (exists (lambda (v) (memq v before)) (free (cdr e)))]
                                      [text (if early? (let ([r (temp)]) (let ([v (value (cdr e) locals depth r)]) (unless (string=? v r) (line depth r " = " v)) r)) #f)])
                                 (cons text (loop (cdr es) (cons (car e) before))))))])
             (for-each (lambda (e text) (line depth (snake (car e)) " = " (or text (value (cdr e) locals depth)))) next texts))]
          [(and (pair? x) (eq? (car x) 'let) (round? x))
           (let-values ([(locals body) (bind x locals depth)]) (turn depth body locals))]
          [(and (pair? x) (eq? (car x) 'begin) (round? x))
           (let each ([xs (cdr x)])
             (if (null? (cdr xs)) (turn depth (car xs) locals)
                 (begin (effect depth (car xs) locals) (each (cdr xs)))))]
          [(and (pair? x) (eq? (car x) 'or-else) (round? x))
           (line depth "if " (truth (cadr x) locals depth) " { return true }")
           (turn depth (caddr x) locals)]
          [(and (pair? x) (eq? (car x) 'if) (round? x))
           (cond
             [(not (round? (caddr x)))
              (line depth "if " (truth (cadr x) locals depth) " {") (leave (+ depth 1) (caddr x) locals) (line depth "}")
              (turn depth (cadddr x) locals)]
             [(not (round? (cadddr x)))
              (line depth "if " (unless-text (cadr x) locals depth) " {") (leave (+ depth 1) (cadddr x) locals) (line depth "}")
              (turn depth (caddr x) locals)]
             [else
              (line depth "if " (truth (cadr x) locals depth) " {") (turn (+ depth 1) (caddr x) locals)
              (line depth "} else {") (turn (+ depth 1) (cadddr x) locals) (line depth "}")])]
          [else (leave depth x locals)]))
      (line depth "while true {")
      (turn (+ depth 1) body locals)
      (line depth "}"))))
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
    [(and (pair? x) (eq? (car x) 'let) (or (effects? x) (loops? x)))
     (let-values ([(locals body) (bind x locals depth)]) (result depth body locals t))]
    [(loop? x) (loop-lines depth x locals t)]
    [(and (pair? x) (eq? (car x) 'or-else) (string=? t "bool") (loops? (caddr x)))
     (line depth "if " (truth (cadr x) locals depth) " { return true }")
     (result depth (caddr x) locals t)]
    [(and (pair? x) (eq? (car x) 'if) (= 4 (length x)) (or (effects? x) (loops? x)))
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
;; What each part of a pattern is given: (name . type) for a name, for
;; :save the symbol, #f for _, and for (list a b) the same of each of a list
(define (keyword-text p) (let ([s (symbol->string p)]) (substring s 1 (string-length s))))
(define (list-pattern? p) (and (pair? p) (eq? (car p) 'list) (for-all symbol? (cdr p))))
;; The types of what the message an arm is for carries. What work sends is
;; (worker key done value), and the value is as that work's.
(define (arm-types arm)
  (let ([tag (car (cadr arm))] [pattern (cdr (cadr arm))])
    (if (eq? tag 'worker)
        (let ([t (and (= 3 (length pattern)) (keyword? (car pattern)) (hashtable-ref results (string->symbol (keyword-text (car pattern))) #f))])
          (and t (eq? ':done (cadr pattern)) (list "string" "string" t)))
        (hashtable-ref tags tag '()))))
(define (carried? pattern ts)
  (and ts (= (length pattern) (length ts))
       (for-all (lambda (p t) (cond [(symbol? p) (or (eq? p '_) (part-read t))] [(list-pattern? p) (and (ends? t "[]") (part-read (elem t)))] [else #f])) pattern ts)
       #t))
(define (arm-locals arm)
  (if (and (eq? (car arm) 'on) (carried? (cdr (cadr arm)) (arm-types arm)))
      (apply append
        (map (lambda (p t)
               (cond [(list-pattern? p) (map (lambda (p) (cons p (elem t))) (filter binder? (cdr p)))]
                     [(binder? p) (list (cons p t))]
                     [else '()]))
             (cdr (cadr arm)) (arm-types arm)))
      '()))
(define (pattern-names arm)
  (filter binder? (apply append (map (lambda (p) (if (list-pattern? p) (cdr p) (list p))) (cdr (cadr arm))))))
(define (emit-form x)
  (define head (and (pair? x) (car x)))
  (define name (and (pair? x) (pair? (cdr x)) (cadr x)))
  (set! temps 0)
  (set! bound '())
  (case head
    [(import view/run view/run-viewport view/run-sized defstruct) (void)]
    [(defsignal)
     (line 0 "var app_" (snake name) " = " (value (caddr x) '() 0)) (newline out)]
    [(defcomputed)
     (line 0 (snake name) "() -> " (hashtable-ref types name #f) " { return " (value (hashtable-ref bodies name #f) '() 0) " }") (newline out)]
    ;; a value the app names: a var, given its value as the app starts
    [(def)
     (let ([t (hashtable-ref types name #f)])
       (line 0 "var app_" (snake name) ": " t (if (record-var? name '()) "? = none" (string-append " = " (zero t))))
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
         ;; (fn [send!] ...): what it does, when it is an effect
         [(eq? (hashtable-ref kinds name #f) 'command)
          (line 0 (snake name) "(" (params-text params ts) ") {")
          (effect 1 (caddr body) (cons (cons (car (cadr body)) "command") (map cons params ts)))
          (line 0 "}") (newline out)]
         [(eq? head 'defn)
          (let* ([locals (map cons params ts)] [t (type-of (cons name params) locals)] [in? (needs-scope? name)]
                 [taken (params-text (append params (if in? '(scope) '())) (append ts (if in? '("Scope") '())))])
            (line 0 (snake name) "(" taken ") " (if (string=? t "void") "" (string-append "-> " t " ")) "{")
            (fluid-let ([scope (and in? "scope")])
              (if (string=? t "void") (effect 1 body locals) (result 1 body locals t)))
            (line 0 "}") (newline out)
            ;; the signal it gives, set
            (when (cell-fn? name)
              (line 0 (snake name) "_set(" (params-text (append params '(to)) (append ts (list t))) ") {")
              (let set ([depth 1] [x body])
                (if (symbol? x) (line depth (var-name x locals) " = to")
                    (begin (line depth "if " (truth (cadr x) locals depth) " {") (set (+ depth 1) (caddr x))
                           (line depth "} else {") (set (+ depth 1) (cadddr x)) (line depth "}"))))
              (line 0 "}") (newline out)))]
         [else
          (line 0 (snake name) "(" (params-text params ts) ") {")
          (element 1 body (map cons params ts))
          (line 0 "}") (newline out)]))]
    [(defevent)
     (let* ([state (car (caddr x))] [event (cadr (caddr x))]
            [ts (or (hashtable-ref param-types name #f) (fail name " is never called"))]
            [st (event-type name)] [locals (map cons (list state event) ts)])
       (line 0 (snake name) "(" (if (eq? state '_) "_unused" (snake state)) ": " (car ts) ", " (snake event) ": Msg) -> " st " {")
       (for-each
         (lambda (arm prepared)
           (let ([guard (car prepared)] [body (cdr prepared)])
             (cond
               [(eq? (car arm) 'on)
                (let* ([tag (car (cadr arm))] [pattern (cdr (cadr arm))] [ts (or (arm-types arm) '())]
                       [places (map (lambda (i) (string-append (snake event) ".parts[" (number->string i) "]")) (iota (length pattern)))]
                       ;; each part, those of a list among them: what is asked of it, where it is, its type
                       [parts (if (carried? pattern ts)
                                  (apply append
                                    (map (lambda (p t place)
                                           (if (list-pattern? p)
                                               (map (lambda (p i) (list p (string-append place ".parts[" (number->string i) "]" (part-read (elem t))))) (cdr p) (iota (length (cdr p))))
                                               (list (list p (string-append place (or (part-read t) ""))))))
                                         pattern ts places))
                                  '())]
                       [names (map (lambda (p) (own-name (car p) (cdr p))) (arm-locals arm))]
                       [renamed (map (lambda (p n) (cons (car p) n)) (arm-locals arm) names)]
                       [called (lambda (p) (cdr (assq p renamed)))]
                       [here (append (map (lambda (p n) (cons n (cdr p))) (arm-locals arm) names) locals)]
                       [guard (and guard (subst guard renamed))] [body (subst body renamed)])
                  (if (not (carried? pattern ts))
                      (untranslated 1 arm)
                      (begin
                        (line 1 "if " (snake event) ".tag == " (str (symbol->string tag))
                              ;; a list as long as the arm says
                              (apply string-append
                                (map (lambda (p place) (if (list-pattern? p) (string-append " && " place ".parts.len == " (number->string (length (cdr p)))) "")) pattern places))
                              ;; a part of the message the arm names outright: :save
                              (apply string-append
                                (map (lambda (e) (if (keyword? (car e)) (string-append " && " (cadr e) " == " (str (keyword-text (car e)))) "")) parts))
                              " {")
                        (for-each (lambda (e) (when (binder? (car e)) (line 2 (snake (called (car e))) " = " (cadr e)))) parts)
                        (if guard
                            (begin (line 2 "if " (truth guard here 2) " {")
                                   (result 3 body here st)
                                   (line 2 "}"))
                            (result 2 body here st))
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
       (hashtable-set! records name (capital name))
       (hashtable-set! kinds (capital name) 'struct)
       (hashtable-set! structs (capital name) fields)
       (for-each (lambda (f) (hashtable-set! accessors (string->symbol (format "~a-~a" name (car f))) (car f))) fields))]
    [(defsignal) (hashtable-set! kinds name 'signal) (hashtable-set! types name (type-of (caddr x) '()))]
    [(defcomputed) (keep! 'computed '() (expand-body '() (caddr x)))]
    [(def) (keep! 'def '() (expand-body '() (caddr x)))]
    [(defn)
     (let* ([params (caddr x)] [body (expand-body params (cons 'begin (cdddr x)))]
            [calls? (let applied? ([b body])
                      (and (pair? b) (not (memq (car b) '(quote lib)))
                           (or (and (memq (car b) params) #t) (exists applied? b))))])
       (keep! (cond [calls? 'inline]
                    [(and (pair? body) (eq? (car body) 'lambda) (= 1 (length (cadr body)))) 'command]
                    [else 'fn])
              params body))]
    [(defview) (keep! 'view (caddr x) (expand-view x))]
    [(defmemo)
     ;; a memoized view's element is keyed by the view's name
     (let* ([params (caddr x)] [body (expand-body params (cons 'begin (cdddr x)))])
       (keep! 'view params
              (let key ([x body])
                (cond [(and (pair? x) (memq (car x) '(let begin)))
                       (append (list-head x (- (length x) 1)) (list (key (car (last-pair x)))))]
                      [(and (pair? x) (pair? (car x)) (eq? (caar x) 'lib) (pair? (cdr x)) (quoted? (cadr x)))
                       (cons (car x) (cons (list 'quote name) (cddr x)))]
                      [else x]))))]
    [(defevent)
     (let ([names (caddr x)])
       (when show-forms (for-each (lambda (arm) (pretty-print (list 'arm (cadr arm) (list-head (cddr arm) (- (length (cddr arm)) (length (arrow arm)))) ) (current-error-port))) (cdddr x)))
       (hashtable-set! arms-of name (cdddr x))
       (keep! 'event names
              ;; each arm: its guard, if it has one, and its body
              (map (lambda (arm)
                     (let ([scope (append names (if (eq? (car arm) 'on) (pattern-names arm) '()))])
                       (cons (and (eq? (car arm) 'on) (arm-guard arm) (expand-body scope (arm-guard arm)))
                             (expand-body scope (cons 'begin (arrow arm))))))
                   (cdddr x))))])
  (unless (memq head '(view/run view/run-viewport view/run-sized))
    ;; a view that calls the canvas or the host loads the libraries that do,
    ;; and they need moi's host, which this Chez is not in. Nothing here runs
    ;; a view: its name is all the forms after it want.
    (guard (c [(and (memq head '(defview defmemo defn defevent)) (who-condition? c) (equal? (condition-who c) "foreign-procedure"))
               (eval `(define ,name #f) env)])
      (eval `(moi-form ,x ()) env))))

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
    (hashtable-set! tags 'timer '("string" "float"))   ; (timer key seconds)
    (for-each (lambda (pair) (hashtable-set! types (car pair) (cadr pair))) (cond [(assq 'types config) => cdr] [else '()]))
    (let* ([files (library-files source (cdar forms))]
           ;; a library's forms: (library name (export ...) (import ...) form ...)
           [libraries (map (lambda (file)
                             (let ([lib (car (read-moi file))])
                               (make-env! file (cdr (cadddr lib)))
                               (for-each prepare! (cddddr lib))
                               (cddddr lib)))
                           files)]
           [run (or (find (lambda (x) (and (pair? x) (memq (car x) '(view/run view/run-viewport view/run-sized)))) forms) (fail "no (view/run ...), (view/run-viewport ...) or (view/run-sized ...)"))]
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
             ;; run gives its view the model; run-viewport the window and the
             ;; part of it clear of the system's bars too, run-sized that part
             [boxes (case (car run) [(view/run-viewport) '("Bounds" "Bounds")] [(view/run-sized) '("Bounds")] [else '()])]
             [look (lambda (model)
                     (let ([ts (cons model boxes)])
                       (hashtable-set! param-types view ts)
                       (discover (hashtable-ref bodies view #f) (map cons (hashtable-ref params-of view #f) ts))))])
        (unless (= (+ 1 (length boxes)) (length (hashtable-ref params-of view '()))) (fail "the view takes " (if (null? boxes) "the model" "the model, and the window's boxes")))
        (look model)
        ;; a model that starts as #f is whatever update first makes it, or nothing
        (when (and (eq? initial #f) (hashtable-ref arms-of update #f))
          (let ([t (exists (lambda (arm prepared)
                             (let ([t (try (lambda () (type-of (cdr prepared) (arm-locals arm))))])
                               (and t (not (string=? t "bool")) t)))
                           (hashtable-ref arms-of update #f) (hashtable-ref bodies update #f))])
            (unless t (fail "the model starts as #f, and no arm of " update " says what else it is: say it in port.inc"))
            (set! model (string-append t "?"))
            (hashtable-clear! param-types)
            (look model)))
        ;; update, twice: what the first time through can not tell of a message
        ;; may be told by what comes after it, as what work gives is
        (hashtable-set! types update model)
        (let ([again (lambda ()
                       (hashtable-set! param-types update (list model "Msg"))
                       (if (hashtable-ref arms-of update #f)
                           (discover-arms update (list model "Msg"))
                           (discover (hashtable-ref bodies update #f) (map cons (hashtable-ref params-of update #f) (list model "Msg")))))])
          (try again)
          (hashtable-clear! param-types)
          (set! strict #t)
          (look model)
          (again))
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
        (let* ([literal (or (number? initial) (string? initial) (boolean? initial) (quoted? initial))]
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
          (line 1 "on_view() callback { " (snake view) "(" held (case (length boxes) [(0) ""] [(1) ", safe_box()"] [else ", screen_box(), safe_box()"]) ") }")
          (line 1 "on_message() callback |event: Msg| { app_model = " (snake update) "(" held ", event) }")
          (line 1 "taps = os_getenv(\"MOI_DUMP\")")
          (line 1 "if taps != null { dump(360, 640, taps) } else { run(" (str (get 'title)) ") }")
          (line 0 "}"))
        (close-port out)
        (display (string-append "aether: wrote " path "\n"))))))

;; ---- the theme, read out of moi ----

(define (theme!)
  (let ([e (copy-environment (scheme-environment))])
    (eval '(import (prefix (moi theme) t:)) e)
    (let ([night (eval 't:night e)] [day (eval 't:day e)]
          [path "ports/aether/moi_theme.ae"])
      (define (value-in theme group key) (eval `(,group ',theme ',key) e))
      ;; Day is Night in other colours. Should he change that, the rest of a
      ;; theme must be asked for by theme too.
      (define (value group key)
        (let ([v (value-in night group key)])
          (unless (equal? v (value-in day group key)) (fail "Day's " key " is not Night's"))
          v))
      (set! out (open-file-output-port path (file-options no-fail) 'block (native-transcoder)))
      (line 0 "// moi's Night and Day themes (scheme/moi/theme.sls), their values read out of moi.")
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
                              (float v) " }")))
                    (cadddr spec))
          (line 1 "return 0.0")
          (line 0 "}"))
        '(("space" "float" t:space (indicator xs sm md lg xl control field ring))
          ("type_size" "float" t:type-size (caption body control title display))
          ("radius" "float" t:radius (mark control panel pill))))
      (newline out)
      (line 0 "// theme is \"night\" or \"day\"")
      (line 0 "color(theme: string, k: string) -> long {")
      (let ([colours (lambda (depth theme)
                       (for-each (lambda (k) (line depth "if k == " (str (symbol->string k)) " { return 0x" (number->string (value-in theme 't:color k) 16) " }"))
                         '(background surface control hover pressed text muted accent accent-hover
                           accent-pressed on-accent focus outline info danger))
                       (line depth "return 0"))])
        (line 1 "if theme == \"day\" {") (colours 2 day) (line 1 "}")
        (colours 1 night))
      (line 0 "}")
      (close-port out)
      (display (string-append "aether: wrote " path "\n")))))

;; ---- moi's own view, laid out: what the port's dump is held to ----

;; The app, as a project moi builds into its own host: a copy of it whose
;; (view/run ...) is a call of tools/aether/oracle.sls's run, which mounts
;; his view in his headless tree and writes it out. Built by moi and run in
;; his host, the app has what it has when it runs: the screen's insets, the
;; host's text measures, its packages.
(define (closing text i)   ; where the form that opens at i closes
  (let loop ([j i] [depth 0] [in-string #f])
    (let ([c (string-ref text j)])
      (cond
        [in-string (loop (+ j 1) depth (not (and (char=? c #\") (not (char=? (string-ref text (- j 1)) #\\)))))]
        [(char=? c #\") (loop (+ j 1) depth #t)]
        [(memv c '(#\( #\[ #\{)) (loop (+ j 1) (+ depth 1) #f)]
        [(memv c '(#\) #\] #\})) (if (= depth 1) j (loop (+ j 1) (- depth 1) #f))]
        [else (loop (+ j 1) depth #f)]))))
(define (find-last text what)
  (let loop ([i (- (string-length text) (string-length what))])
    (cond [(< i 0) #f]
          [(string=? (substring text i (+ i (string-length what))) what) i]
          [else (loop (- i 1))])))
(define (oracle-project dir)
  (let* ([config (read-all (string-append dir "/port.inc"))]
         [source (cadr (assq 'source config))]
         [app (path-parent source)]
         [project? (file-exists? (string-append app "/moi.json"))]
         [out (string-append dir "/build/oracle")]
         [text (call-with-input-file source get-string-all)]
         [header (if (and (>= (string-length text) 7) (string=? (substring text 0 7) "(import")) 0 (fail source ": no import header"))]
         [header-end (closing text header)]
         [run (or (find-last text "(view/run") (fail source ": no (view/run ...)"))]
         [run-end (closing text run)]
         ;; view/run, view/run-viewport or view/run-sized: which, and what it is given
         [head-end (let find ([i run]) (if (memv (string-ref text i) '(#\space #\newline)) i (find (+ i 1))))]
         [kind (substring text (+ run 6) head-end)])
    (system (string-append "rm -rf " out " && mkdir -p " out "/aether"))
    (when project? (system (string-append "cp -R " app "/. " out "/")))
    (system (string-append "cp tools/aether/oracle.sls " out "/aether/"))
    (call-with-output-file (string-append out "/main.moi")
      (lambda (p)
        (put-string p (substring text 0 header-end))
        (put-string p "\n  aether/oracle:aether-oracle")
        (put-string p (substring text header-end run))
        (put-string p (string-append "(aether-oracle/run '" kind (substring text head-end (+ run-end 1))))
        (put-string p (substring text (+ run-end 1) (string-length text))))
      'replace)
    (display (string-append "aether: wrote " out "\n"))))

;; Where moi keeps the sources of the packages a project pins: a directory
;; for each, by the sum moi.json gives. ./moi deps fetches them and checks
;; them against it, and port.sh has it do so first.
(define (package-directories app)
  (let ([project (string-append (if (string=? app "") "." app) "/moi.json")] [what "\"sha256\": \""])
    (if (not (file-exists? project)) '()
        (let* ([text (call-with-input-file project get-string-all)] [n (string-length what)])
          (let loop ([i 0] [acc '()])
            (cond [(> (+ i n 64) (string-length text)) (reverse acc)]
                  [(string=? (substring text i (+ i n)) what)
                   (loop (+ i n 64) (cons (string-append "build/editor-packages/" (string-downcase (substring text (+ i n) (+ i n 64)))) acc))]
                  [else (loop (+ i 1) acc)]))))))
;; An app's own libraries (examples/tasks/tasks/card.moi) are compiled as
;; moi compiles them, beside the build
(define (with-app dir thunk)
  (let* ([config (read-all (string-append dir "/port.inc"))]
         [work (string-append dir "/build/moi")]
         [app (path-parent (cadr (assq 'source config)))])
    (system (string-append "mkdir -p " work "/lib"))
    (parameterize ([compile-file-message #f] [compile-imported-libraries #t]
                   [library-directories (map (lambda (dir) (cons dir (string-append work "/lib")))
                                             (append (list "scheme" (if (string=? app "") "." app)) (package-directories app)))])
      (with-application-libraries work thunk))))

(let ([args (cdr (command-line))])
  (cond
    [(equal? args '("--theme")) (theme!)]
    [(and (= (length args) 2) (string=? (car args) "--oracle")) (oracle-project (cadr args))]
    [(= 1 (length args)) (with-app (car args) (lambda () (translate (car args))))]
    ;; what the translator is given to say: each body as moi's macros and simplify leave it
    [(and (= 2 (length args)) (string=? (car args) "--forms"))
     (set! show-forms #t)
     (with-app (cadr args) (lambda () (translate (cadr args))))]
    [else (fail "usage: tools/aether.ss ports/aether/<app> | --forms ports/aether/<app> | --theme | --oracle ports/aether/<app>")]))
