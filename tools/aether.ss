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
(define (fail . xs)
  (when (and soft (getenv "AETHER_SURVEY")) (display "aether: " (current-error-port)) (for-each (lambda (x) (display x (current-error-port))) xs) (newline (current-error-port)))
  (when soft (soft #f)) (display "aether: " (current-error-port))
  (when debug? (for-each (lambda (x) (let ([t (format "~s" x)]) (display (string-append "  typing " (if (> (string-length t) 300) (substring t 0 300) t) "\n") (current-error-port)))) (list-head typing (min 6 (length typing)))))
  (for-each (lambda (x) (display x (current-error-port))) xs)
  (when at-work (display (format " (in ~a)" at-work) (current-error-port)))
  (newline (current-error-port)) (exit 1))
(define at-work #f)   ; the function being gone into or written, for the message

;; ---- reading, as moi reads ----

(define (strip x)
  (cond [(annotation? x) (strip (annotation-expression x))]
        [(pair? x) (cons (strip (car x)) (strip (cdr x)))]
        [(vector? x) (vector-map strip x)]
        [else x]))
(define (read-moi path)
  (let* ([b (open-file-input-port path)] [sfd (make-source-file-descriptor path b #t)]
         [text (call-with-port (transcoded-port b (native-transcoder)) get-string-all)]
         [p (open-string-input-port text)])
    (let loop ([fp 0] [acc '()])
      (let-values ([(x next) (get-datum/annotations p sfd fp)])
        (if (eof-object? x) (reverse acc)
            (loop next (cons (normal (strip (application-form x text))) acc)))))))
;; (defn name "what it is for" [a] ...) is (defn name [a] ...) here; and one
;; that is written for two counts of arguments, (defn name case ([a] (name a
;; #f)) ([a b] ...)), is the longer, the shorter kept to be written out where
;; it is called
(define shorter (make-hashtable symbol-hash eq?))    ; a name -> ((params body) ...)
(define (normal x)
  (cond
    [(and (pair? x) (eq? (car x) 'library)) (map normal x)]
    [(and (pair? x) (memq (car x) '(defn defview)) (pair? (cdr x)) (pair? (cddr x)) (string? (caddr x)) (pair? (cdddr x)))
     (normal (cons (car x) (cons (cadr x) (cdddr x))))]
    ;; (defn name [(list _ action _)] ...): a parameter taken apart where it is named
    [(and (pair? x) (eq? (car x) 'defn) (pair? (cddr x)) (list? (caddr x)) (exists pair? (caddr x)))
     (let* ([names (map (lambda (p i) (if (pair? p) (string->symbol (format "given-~a" i)) p)) (caddr x) (iota (length (caddr x))))])
       `(defn ,(cadr x) ,names
          (bind ,(apply append (map (lambda (p n) (if (pair? p) (list (list p n)) '())) (caddr x) names)) ,@(cdddr x))))]
    [(and (pair? x) (eq? (car x) 'defn) (pair? (cddr x)) (eq? (caddr x) 'case))
     (let* ([arms (list-sort (lambda (a b) (< (length (car a)) (length (car b)))) (cdddr x))]
            [longest (car (last-pair arms))])
       (hashtable-set! shorter (cadr x) (list-head arms (- (length arms) 1)))
       (cons 'defn (cons (cadr x) longest)))]
    [else x]))
;; A call with the fewer arguments: what the shorter says it is
(define (lengthened x)
  (cond
    [(not (pair? x)) x]
    [(eq? (car x) 'quote) x]
    [(and (symbol? (car x)) (list? x) (hashtable-ref shorter (car x) #f))
     => (lambda (arms)
          (let ([arm (find (lambda (a) (= (length (car a)) (length (cdr x)))) arms)] [args (map lengthened (cdr x))])
            (if (and arm (= 2 (length arm)) (pair? (cadr arm)) (eq? (car (cadr arm)) (car x)))
                (cons (car x) (map (lambda (a) (cond [(memq a (car arm)) => (lambda (m) (list-ref args (- (length (car arm)) (length m))))] [else a])) (cdr (cadr arm))))
                (cons (car x) args))))]
    [(list? x) (map lengthened x)]
    [else x]))
(define (read-all path) (call-with-input-file path (lambda (p) (let loop ([acc '()]) (let ([x (read p)]) (if (eof-object? x) (reverse acc) (loop (cons x acc))))))))

;; ---- expanding, as moi expands ----

(define env #f)
(define (make-env! source imports)
  (set! env (copy-environment (scheme-environment)))
  (for-each
    (lambda (set)
      (let find ([set set])
        (cond [(assoc set named-libraries) => (lambda (e) (name-places! (car e) (cdr e)))]
              [(and (pair? set) (memq (car set) '(prefix only except rename))) (find (cadr set))])))
    (application-imports source imports))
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
;; What an app calls of these is told by its library too, as documents/open! is
;; from window/open!: each library's exports, by the places Chez keeps them in.
;; What is in the app's own libraries goes by its name, with no library: a
;; view's selected is not the app's
(define places (make-hashtable symbol-hash eq?))     ; a place -> documents/open!
(define named-libraries
  '(((moi documents) . "documents") ((moi window) . "window")
    ((moi-csv) . "csv") ((moi-datetime) . "dt") ((moi-pdf) . "pdf") ((moi-pdf bundled) . "fonts")
    ((moi-forms) . "forms") ((moi-sound) . "sound")
    ((moi clipboard) . "clipboard") ((moi-swatches) . "swatches")
    ((moi navigation) . "nav") ((moi navigation ui) . "navui") ((moi database) . "db") ((moi files) . "files") ((moi-i18n) . "i18n")
    ((moi-playback) . "playback") ((moi-mpv) . "mpv") ((moi-metadata) . "metadata") ((moi media-session) . "session")
    ((moi camera) . "camera") ((moi http) . "http") ((moi json) . "json") ((moi-settings store) . "store") ((moi-icons) . "icons")))
(define used-libraries '())
(define (name-places! lib prefix)
  (unless (member lib used-libraries)
    (set! used-libraries (cons lib used-libraries))
    (let ([e (copy-environment (scheme-environment))])
      (eval `(import (prefix ,lib x:)) e)
      (for-each
        (lambda (name)
          (let ([x (guard (c [else #f]) (expand (string->symbol (format "x:~a" name)) e))])
            (when (and (list? x) (= 3 (length x)) (eq? (car x) 'begin) (pair? (caddr x)) (pair? (cdr (caddr x))) (pair? (cadr (caddr x))))
              (hashtable-set! places (cadr (cadr (caddr x))) (if prefix (list 'lib (string->symbol (format "~a/~a" prefix name))) (global name))))))
        (library-exports lib)))))
;; A record is called by its type's name in Aether, which starts with a
;; capital: a page the app makes is a Page
(define records (make-hashtable symbol-hash eq?))    ; page -> Page
(define (capital s) (let ([s (symbol->string s)]) (string->symbol (string-append (string (char-upcase (string-ref s 0))) (substring s 1 (string-length s))))))
(define (global n)
  (cond [(hashtable-ref records n #f)]
        [(assq n renamed) => (lambda (e) (global (cdr e)))]
        [else (hashtable-ref aliases n n)]))
;; (def at view/at): another name for one of moi's, which is what it is here
(define aliases (make-hashtable symbol-hash eq?))    ; at -> (lib at)
;; Two of the app's files may each have a path of their own: the names in the
;; file being read that are another file's too, and what they are called here
(define renamed '())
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
    [(eq? (car x) 'quote) (list 'quote (let q ([d (strip (cadr x))]) (cond [(symbol? d) (name-of d)] [(pair? d) (cons (q (car d)) (q (cdr d)))] [else d])))]
    [(prim? x) (caddr x)]
    [(and (prim? (car x)) (eq? (caddr (car x)) '$set-top-level-value!))
     (list 'set! (global (name-of (cadr (cadr x)))) (plain (caddr x)))]
    [(and (prim? (car x)) (eq? (caddr (car x)) '$top-level-value))
     (let ([n (global (name-of (cadr (cadr x))))])
       (cond [(eq? (cadr (cadr x)) work-cancel) '(lib cancel-work)]
             [(hashtable-ref places (cadr (cadr x)) #f) => values] [(= 3 (cadr (car x))) (if (hashtable-ref structs n #f) n (list 'lib n))] [else n]))]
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
(define (element-role? r) (member r '("child" "children ..." "el" "element" "content" "viewport" "base")))
;; The argument list a call of n arguments is of
(define (roles-for name n)
  (let ([all (hashtable-ref ctors name #f)])
    (and all
         (or (find (lambda (roles) (= (length roles) n)) all)
             (find (lambda (roles) (and (pair? roles) (string=? (car (last-pair roles)) "children ...")
                                        (>= n (- (length roles) 1)))) all)))))

;; ---- what the app defines ----

;; Aether's words that can not be a name
(define reserved
  '("if" "else" "while" "for" "in" "break" "continue" "return" "match" "switch" "case" "default" "when" "defer" "try" "catch"
    "panic" "requires" "ensures" "actor" "receive" "spawn" "send" "reply" "self" "message" "struct" "union" "builder" "callback"
    "let" "var" "const" "import" "as" "export" "exports" "module" "extern" "hide" "seal" "except" "null" "none" "true" "false"
    "main" "print" "make" "int" "long" "float" "bool" "string" "release"
    ;; C's own, which a function of that name would be taken for
    "daylight" "timezone" "signgam"))
(define (snake s)
  ;; star? beside a function star
  (if (and (symbol? s) (asked-of-function? s)) (string-append "is_" (snake-of s)) (snake-of s)))
(define (asked-of-function? s)
  (let* ([text (symbol->string s)] [n (string-length text)])
    (and (> n 1) (char=? #\? (string-ref text (- n 1))) (memq (hashtable-ref kinds (string->symbol (substring text 0 (- n 1))) #f) '(fn view event inline)) #t)))
(define (snake-of s)
  (let ([n (list->string
             (filter (lambda (c) (not (memv c '(#\? #\!))))
                     (map (lambda (c) (if (memv c '(#\- #\/ #\# #\>)) #\_ c)) (string->list (if (symbol? s) (symbol->string s) s)))))])
    (if (member n reserved) (string-append n "_") n)))
;; The words moi_ui.ae gives, which an app's function of the same name would
;; take the place of: that one is app_ and its name
(define runtime-words
  (let* ([text (call-with-input-file "ports/aether/moi_ui.ae" get-string-all)] [n (string-length text)] [what "exports ("]
         [from (let find ([i 0]) (if (string=? (substring text i (+ i (string-length what))) what) (+ i (string-length what)) (find (+ i 1))))])
    (let loop ([i from] [word '()] [acc '()])
      (let* ([c (string-ref text i)] [in? (or (char-alphabetic? c) (char-numeric? c) (char=? c #\_))]
             [acc (if (or in? (null? word)) acc (cons (list->string (reverse word)) acc))])
        (if (char=? c #\)) acc (loop (+ i 1) (if in? (cons c word) '()) acc))))))
(define (fn-name f) (let ([s (snake f)]) (if (member s runtime-words) (string-append "app_" s) s)))
(define types (make-hashtable symbol-hash eq?))      ; a name's Aether type; a function's is what it gives
(define kinds (make-hashtable symbol-hash eq?))      ; signal | computed | view | fn | event | command | def | inline | struct
(define params-of (make-hashtable symbol-hash eq?))  ; a function's parameters
(define bodies (make-hashtable symbol-hash eq?))     ; a function's body, simplified
(define param-types (make-hashtable symbol-hash eq?)); a function's parameters' types, once a call has said
(define structs (make-hashtable symbol-hash eq?))    ; a struct's fields: (name . type or #f) ...
;; moi_ui.ae's own, that an app reads the fields of: (canvas/insets ...), and
;; the bounds a viewport's view is given
(define runtime-structs
  '((CivilDate (year . "int") (month . "int") (day . "int") (week-day . "int")) (Curve) (Source) (moi_forms.Rule) (Pair (a . "float") (b . "float"))
    (Bounds (x . "float") (y . "float") (width . "float") (height . "float"))
    (Insets (left . "float") (top . "float") (right . "float") (bottom . "float") (supported? . "bool"))))
(define (fields-of t)
  (let ([n (string->symbol (bare t))])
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
(define (elem t) (if (string=? t "Datum") t (elem-of t)))
(define (elem-of t) (let* ([t (bare t)] [n (string-length t)]) (if (and (> n 2) (string=? (substring t (- n 2) n) "[]")) (substring t 0 (- n 2)) (fail "not a list's type: " t))))

;; What may be one thing or another is a Part, and its type here says which:
;; "Part:string|string[][]|false", where false is moi's #f and (a;b) a list of
;; an a and a b. A T or #f alone is Aether's T?.
(define (starts? t prefix) (let ([n (string-length t)] [m (string-length prefix)]) (and (>= n m) (string=? (substring t 0 m) prefix))))
(define (union? t) (or (starts? t "Part:") (and (assoc t type-aliases) #t)))
(define (split s c)
  (let loop ([cs (string->list s)] [word '()] [depth 0] [acc '()])
    (cond [(null? cs) (reverse (cons (list->string (reverse word)) acc))]
          [(and (char=? (car cs) c) (= depth 0)) (loop (cdr cs) '() 0 (cons (list->string (reverse word)) acc))]
          [else (loop (cdr cs) (cons (car cs) word) (case (car cs) [(#\() (+ depth 1)] [(#\)) (- depth 1)] [else depth]) acc)])))
;; A pair of two things that differ, (cons 'left 0.5): Pair<string,float>, a Part of two
(define (pair-type? t) (and (starts? t "Pair<") (ends? t ">")))
(define (pair-types t)
  (let loop ([cs (string->list (substring t 5 (- (string-length t) 1)))] [word '()] [depth 0])
    (cond [(null? cs) (fail "no pair: " t)]
          [(and (char=? (car cs) #\,) (= depth 0)) (list (list->string (reverse word)) (list->string (cdr cs)))]
          [else (loop (cdr cs) (cons (car cs) word) (case (car cs) [(#\< #\() (+ depth 1)] [(#\> #\)) (- depth 1)] [else depth]))])))
(define (pair-of a b) (string-append "Pair<" a "," b ">"))
;; What a list of just so many things that differ is of: Part:(string;Msg;bool)
(define (tuple-of t)
  (let ([t (settled t)])
    (cond [(tuple? t) (and (not (ends? t "[]")) (not (ends? t "?")) (tuple-types t))]
          [(union? t) (let ([ts (filter (lambda (a) (and (tuple? a) (not (ends? a "[]")))) (alternatives t))]) (and (pair? ts) (null? (cdr ts)) (tuple-types (car ts))))]
          [else #f])))
(define (tuple? t) (starts? t "("))
(define (tuple-types t) (split (substring t 1 (- (string-length t) 1)) #\;))
(define (alternatives t)
  (cond [(assoc t type-aliases) => (lambda (e) (alternatives (cdr e)))]
        [(union? t) (split (substring t 5 (string-length t)) #\|)]
        [(ends? t "?") (list (substring t 0 (- (string-length t) 1)) "false")]
        [else (list t)]))
(define (one-of ts)
  (let ([t (string-append "Part:" (join ts "|"))])
    (cond [(find (lambda (e) (let ([own (alternatives (cdr e))]) (and (= (length own) (length ts)) (for-all (lambda (a) (member a own)) ts)))) type-aliases) => car]
          [else t])))
(define (either ts)
  (let* ([ts (let once ([ts ts]) (if (null? ts) '() (cons (car ts) (once (remove (car ts) (cdr ts))))))]
         [ts (if (member "bool" ts) (remove "false" ts) ts)] [rest (remove "false" ts)])
    (cond [(null? rest) "bool"]
          ;; Scheme's data may be #f itself
          [(member "Datum" rest) "Datum"]
          [(or (pair? (cdr rest)) (tuple? (car rest))) (one-of ts)]
          [(= 1 (length ts)) (car ts)]
          [else (string-append (car rest) "?")])))
;; Only one thing after all, where a test has said so
(define (settled t) (let ([ts (alternatives t)]) (if (and (union? t) (null? (cdr ts))) (car ts) t)))
;; The locals, where a test has come out so
(define (narrowed test yes? locals)
  (define (keep v pred)
    (let ([e (assq v locals)])
      (if (and e (union? (cdr e)))
          (cons (cons v (one-of (filter pred (alternatives (cdr e))))) locals)
          locals)))
  (cond [(and (symbol? test) (assoc (list 'asks test) locals)) => (lambda (e) (narrowed (cdr e) yes? locals))]
        [(symbol? test) (keep test (lambda (t) (eq? yes? (not (string=? t "false")))))]
        [(and (pair? test) (memq (car test) '(string? symbol?)) (symbol? (cadr test))) (keep (cadr test) (lambda (t) (eq? yes? (string=? t "string"))))]
        ;; (eq? x 'cancelled), which only a word can be; and (pair? x), which only a list
        [(and (pair? test) (eq? (car test) 'eq?) (symbol? (cadr test)) (quoted? (caddr test)) (not yes?)) locals]
        [(and (pair? test) (eq? (car test) 'pair?) (symbol? (cadr test)) (let ([e (assq (cadr test) locals)]) (and e (union? (cdr e)) (exists (lambda (t) (ends? t "[]")) (alternatives (cdr e))))))
         (keep (cadr test) (lambda (t) (eq? yes? (ends? t "[]"))))]
        [(and (pair? test) (eq? (car test) 'not)) (narrowed (cadr test) (not yes?) locals)]
        [(and (pair? test) (asks-record (car test)) (symbol? (cadr test)))
         (let ([name (symbol->string (asks-record (car test)))]) (keep (cadr test) (lambda (t) (eq? yes? (string=? t name)))))]
        [else locals]))
;; What a name is that is given an a here and a b there
(define (width t) (cond [(string=? t "int") 0] [(string=? t "long") 1] [(string=? t "float") 2] [else #f]))
;; One of what an alias may be, with the alias: the alias; and the same of lists of them
(define (under-alias a b)
  (cond [(or (null? type-aliases) (not (string? a)) (not (string? b))) #f]
        [(and (assoc a type-aliases) (member b (alternatives a))) a]
        [(and (assoc b type-aliases) (member a (alternatives b))) b]
        [(and (ends? a "[]") (ends? b "[]") (not (starts? a "Part:")) (not (starts? b "Part:")) (under-alias (elem-of a) (elem-of b)))
         => (lambda (t) (string-append t "[]"))]
        [(and (ends? a "?") (not (starts? a "Part:")) (under-alias (bare a) (bare b))) => values]
        [(and (ends? b "?") (not (starts? b "Part:")) (under-alias a (bare b))) => values]
        [else #f]))
(define (join-types a b)
  (cond [(string=? a b) a]
        [(under-alias a b) => values]
        [(and (width a) (width b)) (if (> (width a) (width b)) a b)]
        [(string=? a "nil") b] [(string=? b "nil") a]
        [(string=? a "Datum") b] [(string=? b "Datum") a]
        ;; a record, or what was passed on as true or not when it was moi's #f: the record, or nothing
        [(and (string=? a "bool") (struct-type? (bare b))) (join-types "false" b)]
        [(and (string=? b "bool") (struct-type? (bare a))) (join-types "false" a)]
        [(string=? a "false") (if (or (string=? b "bool") (ends? b "?")) b (either (append (alternatives b) '("false"))))]
        [(string=? b "false") (join-types b a)]
        [(and (ends? a "?") (ends? b "?") (width (bare a)) (width (bare b))) (string-append (join-types (bare a) (bare b)) "?")]
        [(and (ends? a "?") (or (string=? (bare a) b) (and (width (bare a)) (width b)))) (string-append (join-types (bare a) b) "?")]
        [(ends? b "?") (if (or (string=? (bare b) a) (and (width (bare b)) (width a))) (join-types b a) (either (append (alternatives a) (alternatives b))))]
        [else (either (append (alternatives a) (alternatives b)))]))
;; How a type is written
(define (written t) (if (member t '("Theme" "symbol")) "string" (written-as t)))
;; Scheme's data, a navigation and a visit of one are Parts; a database is SQLite's own
(define (written-as t)
  (cond [(table-type? t) (if (string=? (table-holds t) "bool") "string[]" (string-append (written-as (table-holds t)) "[]"))] [(or (union? t) (pair-type? t) (and (tuple? t) (not (ends? t "[]")) (not (ends? t "?"))) (member t '("Datum" "Nav" "Visit"))) "Part"]
        [(assoc t opaque-types) => cadr]
        [(string=? t "Db") "ptr"]
        [(ends? t "[]") (string-append (written-as (substring t 0 (- (string-length t) 2))) "[]")]
        [(ends? t "?") (string-append (written-as (substring t 0 (- (string-length t) 1))) "?")]
        [else t]))
(define (contains? s what)
  (let ([n (string-length what)]) (let find ([i 0]) (and (<= (+ i n) (string-length s)) (or (string=? (substring s i (+ i n)) what) (find (+ i 1)))))))
(define (join xs sep) (if (null? xs) "" (fold-left (lambda (a b) (string-append a sep b)) (car xs) (cdr xs))))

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
       (or (memq (car x) '(lambda map filter reverse list append iota loop with-output-to-string make-hashtable make-table))
           (member (car x) '((lib with-effects) (lib make-scope) (lib create)))
           (memq (car x) '(open-output-string open-bytes codes cons append remp find list-sort read open-input-file current-date))
           (equal? (car x) '(lib preferences-directory))
           (and (pair? (car x)) (eq? (caar x) 'lib) (exists (lambda (e) (starts? (symbol->string (cadar x)) (string-append (cdr e) "/"))) named-libraries))
           (and (symbol? (car x)) (hashtable-ref kinds (car x) #f) #t)
           (exists heavy? x))))
;; Whether x changes what one of names holds
(define (sets? names x)
  (and (pair? x) (not (eq? (car x) 'quote))
       (or (and (eq? (car x) 'set!) (memq (cadr x) names) #t) (sets? names (car x)) (sets? names (cdr x)))))
;; A loop that goes along a string a character at a time to its end: the
;; characters are taken out of it first, once
(define (along x)
  (define body (cadddr x))
  (define bound (cons (cadr x) (map car (caddr x))))
  (define (calls head)
    (let find ([b body]) (cond [(or (not (pair? b)) (eq? (car b) 'quote)) '()]
                               [(and (eq? (car b) head) (pair? (cdr b)) (symbol? (cadr b)) (not (memq (cadr b) bound))) (list (cadr b))]
                               [else (append (find (car b)) (find (cdr b)))])))
  (let ([s (find (lambda (s) (memq s (calls 'string-ref))) (calls 'string-length))])
    (if (not s) x
        (let ([cs (string->symbol (format "~a-chars" s))])
          `(let ([,cs (codes ,s)])
             (loop ,(cadr x) ,(caddr x)
               ,(let put ([b body])
                  (cond [(or (not (pair? b)) (eq? (car b) 'quote)) b]
                        [(equal? b (list 'string-length s)) (list 'length cs)]
                        [(and (eq? (car b) 'string-ref) (eq? (cadr b) s)) (list 'code-at cs (put (caddr b)))]
                        [else (cons (put (car b)) (put (cdr b)))]))))))))
(define (literal? x) (or (number? x) (string? x) (boolean? x) (and (pair? x) (eq? (car x) 'quote))))
(define own-errors '())                              ; the messages of the errors the app itself raises
(define (errors-in x)
  (cond [(not (pair? x)) '()]
        [(and (eq? (car x) 'error) (list? x) (>= (length x) 3) (string? (caddr x))) (list (caddr x))]
        [else (append (errors-in (car x)) (errors-in (cdr x)))]))
(define (raises? x) (and (pair? x) (eq? (car x) 'error) (= 3 (length x)) (quoted? (cadr x)) (string? (caddr x))))
(define (check? x)   ; a record's or a macro's own check of its argument, which the Aether type is
  (and (pair? x) (eq? (car x) 'if) (= 4 (length x))
       (exists (lambda (branch) (and (pair? branch) (memq (car branch) '(assertion-violation error)) (not (and (raises? branch) (member (caddr branch) own-errors))))) (cddr x)) #t))
;; A record field's default: what the function moi keeps for it gives
(define (default-of g)
  (let ([v ((#%$top-level-value g))])
    (cond [(null? v) '(quote ())] [(symbol? v) (list 'quote v)] [(or (number? v) (string? v) (boolean? v)) v]
          [(navigation-of v) => values]
          ;; one that is worked out as the record is made, (today): the form of a
          ;; record's that comes to this now, to be worked out then
          [(find (lambda (form) (equal? v (guard (c [else (void)]) (eval form env)))) computed-defaults) => (lambda (form) (expand-body '() form))]
          [else (fail "a default that is no literal: " v)])))
(define computed-defaults '())
(define falsy-parts '())   ; a message's tag and a part's place in it, where it is made with #f there
;; A navigation that a record starts with, made again from what is in it:
;; (navigation/start (navigation/screen 'library #f "All") ...)
(define (navigation-of v)
  (and (record? v) (eq? (record-type-name (record-rtd v)) 'navigation)
       (let* ([get (lambda (r i) ((record-accessor (record-rtd r) i) r))]
              [datum (lambda (d) (if (or (symbol? d) (null? d) (pair? d) (vector? d)) (list 'quote d) d))])
         `((lib nav/start) ,@(map (lambda (tab) (let ([page (cadr tab)]) `((lib nav/screen) (quote ,(get page 1)) ,(datum (get page 2)) ,(datum (get page 3))))) (get v 0))))))
;; The name the app gave what p is: p is bound to it, perhaps by way of
;; another name of moi's making. The expander renames the app's names too,
;; and keeps how they are written; its own are g and a number.
(define (made? n)
  (let ([s (symbol->string n)])
    (and (> (string-length s) 1) (char=? #\g (string-ref s 0)) (for-all char-numeric? (cdr (string->list s))))))
(define (called p body)   ; said, of a p that is not made
  (and (pair? body) (eq? (car body) 'let) (= 1 (length (cadr body))) (eq? (cadr (car (cadr body))) p) (made? (car (car (cadr body))))
       (said (car (car (cadr body))) (caddr body))))
;; The same of several at once: each is bound to a name of moi's making, and
;; those are to the app's, all of them inside one another
(define (all-said ps body)
  (let look ([body body] [as (map cons ps ps)])
    (if (and (pair? body) (eq? (car body) 'let) (for-all (lambda (b) (exists (lambda (a) (eq? (cdr a) (cadr b))) as)) (cadr body)))
        (look (caddr body)
          (map (lambda (a) (cond [(find (lambda (b) (eq? (cadr b) (cdr a))) (cadr body)) => (lambda (b) (cons (car a) (car b)))] [else a])) as))
        (and (for-all (lambda (a) (not (made? (cdr a)))) as) (map cdr as)))))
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
    ;; a list of effects put together by hand: (cons effect (if audio? '() (list effect)))
    [(and (pair? x) (eq? (car x) 'cons) (= 3 (length x)) (effect-form? (cadr x)))
     (let ([more (commands (caddr x) env)]) (and more (cons (cadr x) more)))]
    [(and (pair? x) (eq? (car x) 'list) (pair? (cdr x)) (for-all effect-form? (cdr x))) (cdr x)]
    [(and (pair? x) (eq? (car x) 'if) (= 4 (length x)))
     (let ([a (commands (caddr x) env)] [b (commands (cadddr x) env)])
       (and a b (or (pair? a) (pair? b))
            (append (map (lambda (e) `(if ,(cadr x) ,e (void))) a) (map (lambda (e) `(if (not ,(cadr x)) ,e (void))) b))))]
    [else #f]))
(define (effect-form? e) (and (pair? e) (pair? (car e)) (eq? (caar e) 'lib) (memq (cadar e) '(after every cancel cancel-work perform)) #t))
(define (element-call? x)   ; whether x gives an element
  (and (pair? x)
       (cond [(memq (car x) '(let begin)) (element-call? (car (last-pair x)))]
             [(eq? (car x) 'if) (and (= 4 (length x)) (or (element-call? (caddr x)) (element-call? (cadddr x))))]
             [(symbol? (car x)) (eq? (hashtable-ref kinds (car x) #f) 'view)]
             [(and (pair? (car x)) (eq? (caar x) 'lib))
              (or (memq (cadar x) '(paint slide make-presence scroll-request lazy-column))
                  (let ([roles (roles-for (cadar x) (length (cdr x)))]) (and roles (or (exists element-role? roles) (memq (cadar x) '(spacer label button text-button icon-button checkbox checkmark field switch radio slider progress-bar status))))))]
             [else #f])
       #t))
;; Whether a function is handed an element, or a function it calls: it has no
;; Aether of its own, and is written out where it is called
(define (handed? params body)
  (let look ([b body])
    (and (pair? b) (not (memq (car b) '(quote lib)))
         (or (and (memq (car b) params) (pair? (cdr b)) #t)
             (and (pair? (car b)) (eq? (caar b) 'lib) (list? b)
                  (let ([roles (if (eq? (cadar b) 'paint) '("painter" "el") (roles-for (cadar b) (length (cdr b))))])
                    (and roles (let each ([rs roles] [as (cdr b)])
                                 (and (pair? as)
                                      (or (and (memq (car as) params) (or (element-role? (car rs)) (member (car rs) '("handler" "painter"))) #t)
                                          (each (if (string=? (car rs) "children ...") rs (cdr rs)) (cdr as))))))))
             (and (list? b) (exists look b))))))
(define (paints? x) (and (pair? x) (not (eq? (car x) 'quote)) (or (lib-head? x 'paint) (exists paints? (if (list? x) x '())))))
;; A function inside another, that is called more than once or in a loop, is
;; one of its own: what it uses of the other's names it is given
(define inside #f)                                   ; the name of the form being made ready
(define lifted (make-hashtable symbol-hash eq?))     ; a form's name -> those that were inside it
(define (lift? name f body)
  (and inside (pair? f) (eq? (car f) 'lambda) (list? (cadr f)) (or (pair? (cadr f)) (pair? (caddr f))) (not (handed? (cadr f) (caddr f)))
       ;; one that puts something in a table of the function's stays in it
       (not (let puts? ([b (caddr f)]) (and (pair? b) (not (eq? (car b) 'quote)) (or (and (eq? (car b) 'hashtable-set!) (symbol? (cadr b)) (not (memq (cadr b) (cadr f)))) (exists puts? (if (list? b) b '()))))))
       (not (memq (car f) (free f)))
       (let ([n (uses name body)] [called (calls-of name body)])
         (or (and (>= n 2) (= n called)) (and (paints? f) (> n 0))))))
(define (calls-of name x)
  (cond [(or (not (pair? x)) (memq (car x) '(quote lib))) 0]
        [(list? x) (+ (if (eq? (car x) name) 1 0) (apply + (map (lambda (e) (calls-of name e)) x)))] [else 0]))
(define (free-values x)   ; what is free in x and is a value, not a word that is called
  (cond
    [(symbol? x) (list x)]
    [(not (pair? x)) '()]
    [(memq (car x) '(quote lib)) '()]
    [(eq? (car x) 'field) (free-values (cadr x))]
    [(eq? (car x) 'lambda) (remp (lambda (v) (memq v (cadr x))) (free-values (caddr x)))]
    [(eq? (car x) 'let)
     (append (apply append (map (lambda (b) (free-values (cadr b))) (cadr x)))
             (remp (lambda (v) (assq v (cadr x))) (apply append (map free-values (cddr x)))))]
    [(loop? x)
     (append (apply append (map (lambda (b) (free-values (cadr b))) (caddr x)))
             (remp (lambda (v) (assq v (caddr x))) (free-values (cadddr x))))]
    [else (append (if (pair? (car x)) (free-values (car x)) '()) (apply append (map free-values (cdr x))))]))
(define (lift! name f)
  (let* ([own (string->symbol (format "~a-~a" inside name))]
         [caught (let once ([vs (free-values f)])
                   (cond [(null? vs) '()] [(or (memq (car vs) (cdr vs)) (not (memq (car vs) around))) (once (cdr vs))] [else (cons (car vs) (once (cdr vs)))]))]
         [params (append (cadr f) caught)]
         ;; one that gives what makes a message of a value, (state/event-fn :change i), is written out where it is called
         [kind (cond [(element-call? (caddr f)) 'view]
                     [(and (lib-head? (caddr f) 'event-fn) (pair? (cdr (caddr f))) (quoted? (cadr (caddr f)))) 'inline]
                     [else 'fn])])
    (when show-forms (pretty-print (list own kind params (caddr f)) (current-error-port)))
    (hashtable-set! kinds own kind) (hashtable-set! params-of own params) (hashtable-set! bodies own (caddr f))
    (hashtable-set! lifted inside (append (hashtable-ref lifted inside '()) (list own)))
    `(lambda ,(cadr f) (,own ,@params))))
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
;; (match event (on :field [index value] => body) ... (else => rest)), as its
;; macro leaves each arm: a function miss for what the arms after it come to,
;; and the message taken apart a pair at a time, each step going to (miss)
;; where it does not fit. Here: (if (msg-is event 'field 2 #t) (let ([index
;; (msg-part event 'field 0)] ...) body) rest). [& _] takes any number of parts.
(define (match-arm x)
  (and (eq? (car x) 'let) (= 1 (length (cadr x))) (null? (cdddr x))
       (eq? (car (car (cadr x))) 'miss) (thunk? (cadr (car (cadr x))))
       (let ([rest (caddr (cadr (car (cadr x))))])
         (call/cc
           (lambda (no)
             (let walk ([t (caddr x)] [places '()] [value #f] [tag #f] [least 0] [exact #f])
               (define (place g) (cond [(assq g places) => cdr] [else #f]))
               (define (missed? t) (equal? t '(miss)))
               (cond
                 [(and (pair? t) (eq? (car t) 'if) (= 4 (length t)) (missed? (cadddr t)) (pair? (cadr t)) (= 2 (length (cadr t))) (symbol? (cadr (cadr t)))
                       (memq (car (cadr t)) '(pair? null? list?)))
                  (let* ([g (cadr (cadr t))] [first? (and (not value) (eq? (car (cadr t)) 'pair?))]
                         [places (if first? (list (cons g (cons 'tail 0))) places)] [at (cond [(assq g places) => cdr] [else #f])])
                    (unless (and at (eq? (car at) 'tail)) (no #f))
                    (case (car (cadr t))
                      [(pair?) (walk (caddr t) places (or value g) tag (max least (+ 1 (cdr at))) exact)]
                      [(null?) (walk (caddr t) places value tag (cdr at) #t)]
                      [else (walk (caddr t) places value tag least exact)]))]
                 [(and (pair? t) (eq? (car t) 'if) (= 4 (length t)) (missed? (cadddr t)) (pair? (cadr t)) (eq? (car (cadr t)) 'equal?)
                       (equal? (place (cadr (cadr t))) '(elem . 0)) (quoted? (caddr (cadr t))))
                  (walk (caddr t) places value (cadr (caddr (cadr t))) least exact)]
                 [(and (pair? t) (eq? (car t) 'let) (= 1 (length (cadr t))) (null? (cdddr t)) (pair? (cadr (car (cadr t))))
                       (memq (car (cadr (car (cadr t)))) '(car cdr)) (place (cadr (cadr (car (cadr t))))))
                  => (lambda (at)
                       (unless (eq? (car at) 'tail) (no #f))
                       (walk (caddr t)
                             (cons (cons (car (car (cadr t))) (if (eq? (car (cadr (car (cadr t)))) 'car) (cons 'elem (cdr at)) (cons 'tail (+ 1 (cdr at))))) places)
                             value tag least exact))]
                 [(not (and value tag)) (no #f)]
                 [else
                  ;; the arm's own names, each one of the message's parts, and its body
                  (let* ([named? (and (pair? t) (eq? (car t) 'let) (null? (cdddr t)) (for-all (lambda (b) (and (symbol? (cadr b)) (place (cadr b)))) (cadr t)))]
                         [names (if named? (cadr t) '())] [body (if named? (caddr t) t)]
                         [names (filter (lambda (b) (or (eq? (car (place (cadr b))) 'elem) (memq (car b) (free body)))) names)])
                    (when (or (memq 'miss (free body)) (exists (lambda (g) (memq (car g) (free body))) places)
                              (exists (lambda (b) (not (eq? (car (place (cadr b))) 'elem))) names))
                      (no #f))
                    `(if (msg-is ,value (quote ,tag) ,(- least 1) ,exact)
                         ,(if (null? names) body
                              `(let ,(map (lambda (b) (list (car b) `(msg-part ,value (quote ,tag) ,(- (cdr (place (cadr b))) 1)))) names) ,body))
                         ,rest))])))))))
;; A function that is made where it is wanted: (if narrow? (fn [x y] ...) (fn
;; [x y] ...)), (let ([s ...]) (fn [x y] ...)), or #f where there is none. What
;; it is called with goes in to each; asked whether it is there, it says.
;; (Group? x): the record it asks after
(define (asks-record f)
  (and (symbol? f)
       (let* ([text (symbol->string f)] [n (string-length text)])
         (and (> n 1) (char=? #\? (string-ref text (- n 1)))
              (let ([name (string->symbol (substring text 0 (- n 1)))]) (and (hashtable-ref structs name #f) name))))))
;; What a let's name holds: what it is given, and where its body changes it,
;; that too. One that starts as #f and is given something later may not be there.
(define (binding-type b body locals)
  (let ([t (type-of (cadr b) locals)] [name (car b)])
    (if (not (and sona-ways? (sets? (list name) body))) t
        (let ([ts '()])
          (let walk ([x body] [locals (cons (cons name t) locals)])
            (when (and (pair? x) (not (memq (car x) '(quote lib))))
              (cond [(and (eq? (car x) 'set!) (eq? (cadr x) name))
                     (unless (eq? (caddr x) #f) (let ([u (try (lambda () (type-of (caddr x) locals)))]) (when u (set! ts (cons u ts)))))]
                    [(and (eq? (car x) 'let) (list? (cadr x)))
                     (for-each (lambda (e) (walk (cadr e) locals)) (cadr x))
                     (walk (cddr x) (append (filter values (map (lambda (e) (let ([u (try (lambda () (type-of (cadr e) locals)))]) (and u (cons (car e) u)))) (cadr x))) locals))]
                    [else (walk (car x) locals) (when (pair? (cdr x)) (walk (cdr x) locals))])))
          (fold-left (lambda (t u) (cond [(and (width t) (width u)) (join-types t u)]
                                         [(and (string=? t "bool") (eq? (cadr b) #f) (not (string=? u "bool"))) (if (ends? u "?") u (string-append u "?"))]
                                         [else t]))
                     t (reverse ts))))))
;; (let ([group? (Group? entry)]) ...): group? says which record entry is, wherever it is asked
(define (asked-in bindings)
  (filter values (map (lambda (b) (and (pair? (cadr b)) (asks-record (car (cadr b))) (symbol? (cadr (cadr b))) (cons (list 'asks (car b)) (cadr b)))) bindings)))
;; Of the records a union may be, the one that has a field
(define (record-with t field)
  (let ([found (filter (lambda (a) (and (struct-name? a) (assq field (hashtable-ref structs (string->symbol a) '())))) (alternatives t))])
    (and (pair? found) (null? (cdr found)) (string->symbol (car found)))))
;; Where a table's names are: the table itself where it holds nothing else, or the list beside it
(define (table-keys name locals)
  (if (string=? (table-holds (type-of name locals)) "bool") (snake name) (string-append (snake name) "_keys")))
;; What a table holds, by its name: told where something is put in it
(define table-types (make-hashtable symbol-hash eq?))
(define (table-type? t) (and (starts? t "Table<") (ends? t ">")))
(define (table-holds t) (substring t 6 (- (string-length t) 1)))
(define (tag-chain ev chain)
  (define (cdrs e n) (cond [(eq? e 'value) n] [(and (pair? e) (eq? (car e) 'cdr) (= 2 (length e))) (cdrs (cadr e) (+ n 1))] [else #f]))
  (define (parts body tag)
    (let put ([b body])
      (cond [(equal? b '(car value)) `(msg-part ,ev (quote ,tag) 0)]
            [(and (pair? b) (eq? (car b) 'list-ref) (eq? (cadr b) 'value) (integer? (caddr b))) `(msg-part ,ev (quote ,tag) ,(caddr b))]
            [(or (not (pair? b)) (eq? (car b) 'quote)) b]
            [else (cons (put (car b)) (put (cdr b)))])))
  (define (arm a tag)   ; (count . body), or #f
    (cond [(and (pair? a) (eq? (car a) 'if) (= 4 (length a)) (equal? (cadr a) `(null? (cdr ,ev)))) (cons 0 (caddr a))]
          [(and (pair? a) (eq? (car a) 'let) (equal? (cadr a) `((value (cdr ,ev)))))
           (let walk ([s (caddr a)])
             (and (pair? s) (eq? (car s) 'if) (= 4 (length s)) (pair? (cadr s))
                  (cond [(and (eq? (car (cadr s)) 'pair?) (cdrs (cadr (cadr s)) 0)) (walk (caddr s))]
                        [(and (eq? (car (cadr s)) 'null?) (cdrs (cadr (cadr s)) 0))
                         => (lambda (n) (let ([body (parts (caddr s) tag)]) (and (not (memq 'value (free body))) (cons n body))))]
                        [else #f])))]
          [else #f]))
  (let walk ([c chain])
    (cond [(and (pair? c) (eq? (car c) 'if) (= 4 (length c)) (pair? (cadr c)) (eq? (car (cadr c)) 'member) (eq? (cadr (cadr c)) 't)
                (pair? (caddr (cadr c))) (eq? (car (caddr (cadr c))) 'quote) (= 1 (length (cadr (caddr (cadr c))))))
           (let* ([tag (car (cadr (caddr (cadr c))))] [a (arm (caddr c) tag)] [rest (walk (cadddr c))])
             (and a (or rest (not (memq 't (free (cadddr c)))))
                  `(if (msg-is ,ev (quote ,tag) ,(car a) #t) ,(cdr a) ,(or rest (cadddr c)))))]
          [(memq 't (free c)) #f]
          [else c])))
(define (made-function? x)
  (and (pair? x)
       (cond [(eq? (car x) 'lambda) (list? (cadr x))]
             [(eq? (car x) 'if) (and (= 4 (length x))
                                     (let ([a (made-function? (caddr x))] [b (made-function? (cadddr x))])
                                       (or (and a b) (and a (eq? (cadddr x) #f)) (and b (eq? (caddr x) #f)))))]
             [(eq? (car x) 'let) (and (null? (cdddr x)) (made-function? (caddr x)))]
             [else #f])
       #t))
(define (apply-made f args)
  (cond [(eq? f #f) '(void)]
        [(eq? (car f) 'lambda) `(let ,(map list (cadr f) args) ,(caddr f))]
        [(eq? (car f) 'if) `(if ,(cadr f) ,(apply-made (caddr f) args) ,(apply-made (cadddr f) args))]
        [else
         ;; a name it binds that what it is called with has too is another in here
         (let* ([used (apply append (map free args))]
                [renames (filter values (map (lambda (b) (and (memq (car b) used) (cons (car b) (fresh (car b))))) (cadr f)))]
                [body (if (null? renames) (caddr f) (subst (caddr f) renames))])
           `(let ,(map (lambda (b) (list (cond [(assq (car b) renames) => cdr] [else (car b)]) (cadr b))) (cadr f)) ,(apply-made body args)))]))
;; What a function that is made gives, of what it is called with, or #f where there is none
(define (made-gives f names)
  (cond [(eq? f #f) #f]
        [(eq? (car f) 'lambda) (subst (caddr f) (map cons (cadr f) names))]
        [(eq? (car f) 'if) `(if ,(cadr f) ,(made-gives (caddr f) names) ,(made-gives (cadddr f) names))]
        [else `(let ,(cadr f) ,(made-gives (caddr f) names))]))
(define (made-there f)
  (cond [(eq? f #f) #f]
        [(eq? (car f) 'lambda) #t]
        [(eq? (car f) 'if) (let ([a (made-there (caddr f))] [b (made-there (cadddr f))]) (if (equal? a b) a `(if ,(cadr f) ,a ,b)))]
        [else (let ([inner (made-there (caddr f))])
                (if (exists (lambda (b) (memq (car b) (free inner))) (cadr f)) `(let ,(cadr f) ,inner) inner))]))
(define (app-function? f) (or (and (symbol? f) (or (hashtable-ref accessors f #f) (memq (hashtable-ref kinds f #f) '(fn view)))) (and (pair? f) (eq? (car f) 'lib))))
(define around '())                                  ; the locals around what is being simplified
(define (simplify x)
  (let ([names (cond [(not (pair? x)) '()] [(and (eq? (car x) 'lambda) (list? (cadr x))) (cadr x)] [(memq (car x) '(let letrec letrec*)) (map car (cadr x))] [(loop? x) (map car (caddr x))] [else '()])])
    (if (null? names) (simplified x) (fluid-let ([around (append names around)]) (simplified x)))))
(define (simplified x)
  (cond
    [(not (pair? x)) x]
    ;; a function that has a name for calling itself, which it does not
    [(and (eq? (car x) 'letrec) (= 1 (length (cadr x))) (eq? (caddr x) (car (car (cadr x)))) (pair? (cadr (car (cadr x)))) (eq? (car (cadr (car (cadr x)))) 'lambda)
          (not (memq (caddr x) (free (cadr (car (cadr x)))))))
     (simplify (cadr (car (cadr x))))]
    ;; a file is read whole as it is opened, so there is nothing to close
    [(and (eq? (car x) 'dynamic-wind) (= 4 (length x)) (eq? (cadr x) 'void) (thunk? (caddr x)) (thunk? (cadddr x)) (pair? (caddr (cadddr x))) (eq? (car (caddr (cadddr x))) 'close-input-port))
     (simplify (caddr (caddr x)))]
    ;; (let name ([i 0]) ... (name (+ i 1))), and do, which is one
    [(and (pair? (car x)) (eq? (caar x) 'letrec) (= 1 (length (cadr (car x)))) (eq? (caddr (car x)) (car (car (cadr (car x)))))
          (pair? (cadr (car (cadr (car x))))) (eq? (car (cadr (car (cadr (car x))))) 'lambda))
     (let* ([name (caddr (car x))] [f (cadr (car (cadr (car x))))]
            ;; one the app calls loop goes by another name here, where loop says what the form is
            [f (if (eq? name 'loop) (subst f '((loop . loop-again))) f)] [name (if (eq? name 'loop) 'loop-again name)])
       (along `(loop ,name ,(map (lambda (v a) (list v (simplify a))) (cadr f) (cdr x)) ,(body-of (cddr f)))))]
    ;; (let-values [[out data] (open-bytevector-output-port)] ...): somewhere
    ;; to put bytes, and (data) what has been put there
    [(and (eq? (car x) 'call-with-values) (thunk? (cadr x)) (equal? (caddr (cadr x)) '(open-bytevector-output-port))
          (eq? (car (caddr x)) 'case-lambda) (= 2 (length (car (cadr (caddr x))))))
     (let* ([clause (cadr (caddr x))] [port (car (car clause))] [data (cadr (car clause))])
       (simplify `(let ([,port (open-bytes)]) ,(subst (cadr clause) (list (cons data `(lambda () (take-bytes ,port))))))))]
    ;; (if-let [name e] ...) tests its own v, and calls it name inside
    [(and (eq? (car x) 'let) (= 1 (length (cadr x))) (eq? (car (car (cadr x))) 'v) (null? (cdddr x))
          (pair? (caddr x)) (eq? (car (caddr x)) 'if) (eq? (cadr (caddr x)) 'v) (called 'v (caddr (caddr x))))
     => (lambda (name) (simplify `(let ([,name ,(cadr (car (cadr x)))]) ,(subst (caddr x) (list (cons 'v name))))))]
    [(loop? x) `(loop ,(cadr x) ,(map (lambda (b) (list (car b) (simplify (cadr b)))) (caddr x)) ,(simplify (cadddr x)))]
    ;; (memq x '(save pdf csv)), asked as case asks it
    [(and (memq (car x) '(memq memv member)) (= 3 (length x)) (pair? (caddr x)) (eq? (car (caddr x)) 'quote) (pair? (cadr (caddr x))))
     (list 'member (simplify (cadr x)) (caddr x))]
    [(and (eq? (car x) 'memv) (= 3 (length x)) (symbol? (cadr x)) (symbol? (caddr x))) `(exists (lambda (item) (= item ,(cadr x))) ,(caddr x))]
    ;; '(unit pages) is (list 'unit 'pages): a message that carries something
    [(and (eq? (car x) 'quote) (pair? (cadr x)) (list? (cadr x)) (symbol? (car (cadr x))) (pair? (cdr (cadr x))) (for-all (lambda (d) (or (symbol? d) (literal? d))) (cadr x)))
     (cons 'list (map (lambda (d) (if (symbol? d) (list 'quote d) d)) (cadr x)))]
    [(eq? (car x) 'quote) x]
    ;; a body's own (def ...)s, each seeing those before it, are lets one in another
    [(and (eq? (car x) 'letrec*) (pair? (cadr x)))
     (let ([b (car (cadr x))])
       (when (or (memq (car b) (free (cadr b))) (exists (lambda (later) (memq (car later) (free (cadr b)))) (cdr (cadr x))))
         (fail "a definition inside a function that uses itself, or one after it: " (car b)))
       (simplify `(let (,b) ,(if (null? (cdr (cadr x))) (body-of (cddr x)) `(letrec* ,(cdr (cadr x)) ,@(cddr x))))))]
    [(eq? (car x) 'lib) x]
    ;; moi-playback's document provider is Android's, and is never here
    [(equal? x '((lib playback/document-provider?))) #f]
    ;; (cond ... (else ...))
    [(and (eq? (car x) 'if) (eq? (cadr x) #t)) (simplify (caddr x))]
    [(eq? (car x) 'field) x]
    ;; (fn [t] ...) arrives as a name of moi's making, bound to t inside: t it is
    [(and (eq? (car x) 'lambda) (= 1 (length (cadr x))) (null? (cdddr x)) (said (car (cadr x)) (caddr x)))
     => (lambda (name) (simplify `(lambda (,name) ,(subst (caddr x) (list (cons (car (cadr x)) name))))))]
    [(and (eq? (car x) 'lambda) (pair? (cadr x)) (pair? (cdr (cadr x))) (for-all made? (cadr x)) (null? (cdddr x)) (all-said (cadr x) (caddr x)))
     => (lambda (names) (simplify `(lambda ,names ,(subst (caddr x) (map cons (cadr x) names)))))]
    [(eq? (car x) 'lambda) `(lambda ,(cadr x) ,(body-of (cddr x)))]
    [(eq? (car x) 'begin) (body-of (cdr x))]
    ;; an arm of a (match event (on :tag [a b] => ...) ...)
    [(match-arm x) => simplify]
    ;; a defevent inside a function, as its macro leaves it: the message's tag
    ;; asked for first, then that it is as long as the arm says
    [(and (eq? (car x) 'let) (= 1 (length (cadr x))) (null? (cdddr x)) (eq? (car (car (cadr x))) 't)
          (let ([v (cadr (car (cadr x)))]) (and (pair? v) (eq? (car v) 'car) (symbol? (cadr v))
                                                (tag-chain (cadr v) (simplify (caddr x))))))
     => values]
    ;; (or a b), as the expander leaves it
    [(and (eq? (car x) 'let) (= 1 (length (cadr x))) (null? (cdddr x)) (pair? (caddr x)) (eq? (car (caddr x)) 'if)
          (= 4 (length (caddr x))) (eq? (cadr (caddr x)) (caar (cadr x))) (eq? (caddr (caddr x)) (caar (cadr x))))
     (let ([a (simplify (cadr (car (cadr x))))] [b (simplify (cadddr (caddr x)))])
       (cond [(eq? a #f) b] [(and (eq? b #t) (not (heavy? a))) #t] [else (list 'or-else a b)]))]
    [(eq? (car x) 'let)
     (let* ([bindings (map (lambda (b) (list (car b) (simplify (cadr b)))) (cadr x))]
            [lifted-here '()]
            [bindings (map (lambda (b) (if (lift? (car b) (cadr b) (cons 'begin (cddr x))) (begin (when (thunk? (cadr b)) (set! lifted-here (cons (car b) lifted-here))) (list (car b) (lift! (car b) (cadr b)))) b)) bindings)]
            ;; a function inside goes where it is called before what is in there is lifted in its turn
            ;; a let's values are of what is around it: a name it binds that one of
            ;; them has of its own, from there, is another here
            [clash (filter (lambda (n) (exists (lambda (b) (memq n (free (cadr b)))) bindings)) (map car bindings))]
            [renames (map (lambda (n) (cons n (fresh n))) clash)]
            [x (if (null? renames) x (cons* (car x) (cadr x) (subst (cddr x) renames)))]
            [bindings (map (lambda (b) (cond [(assq (car b) renames) => (lambda (r) (list (cdr r) (cadr b)))] [else b])) bindings)]
            [functions (filter (lambda (b) (and (pair? (cadr b)) (or (and (eq? (car (cadr b)) 'lambda) (or (memq (car b) lifted-here) (not (thunk? (cadr b))))) (and (not (eq? (car (cadr b)) 'lambda)) (made-function? (cadr b))))
                                                (not (sets? (list (car b)) (cddr x))))) bindings)]
            [bindings (remp (lambda (b) (memq b functions)) bindings)]
            [body (body-of (subst (cddr x) (map (lambda (b) (cons (car b) (cadr b))) functions)))]
            [gone (filter (lambda (b)
                            (let ([v (cadr b)])
                              (and
                               ;; what changes, or is made of what does, stays as it was named
                               (not (sets? (cons (car b) (free v)) body))
                               (not (and (thunk? v) (sets? (free v) v)))
                               (or (symbol? v) (element-call? v)
                                  (and sona-ways? (pair? v) (eq? (car v) 'list) (pair? (cdr v)) (for-all (lambda (a) (or (symbol? a) (literal? a))) (cdr v)) (<= (uses (car b) body) 1))
                                  (and (made? (car b)) (pair? v) (memq (car v) '(car cdr list-ref)) (let plain? ([e (cadr v)]) (or (symbol? e) (and (pair? e) (memq (car e) '(car cdr list-ref field)) (plain? (cadr e))))))
                                  (and (pair? v) (eq? (car v) 'list) (pair? (cdr v)) (for-all element-call? (cdr v)) (<= (uses (car b) body) 1))
                                  ;; (case s.mode ...), which looks at it again for each of its cases
                                  (and (eq? (car b) 't) (pair? v) (eq? (car v) 'field) (symbol? (cadr v)) (pair? body) (eq? (car body) 'if)
                                       (pair? (cadr body)) (eq? (car (cadr body)) 'member) (eq? (cadr (cadr body)) 't)) (literal? v) (and (pair? v) (eq? (car v) 'lambda))
                                  (and (lib-head? body 'slide) (eq? (list-ref body 6) (car b)))   ; the element itself
                                  (and (not (heavy? v)) (<= (uses (car b) body) 1))))))
                          bindings)]
            [kept (remp (lambda (b) (memq b gone)) bindings)]
            [body (if (null? gone) body (simplify (subst body (map (lambda (b) (cons (car b) (cadr b))) gone))))])
       ;; a table of things by their names: what it is called goes with it, to say what it holds
       (let ([kept (map (lambda (b)
                          (let ([v (cadr b)])
                            (if (or (and (pair? v) (eq? (car v) 'make-hashtable))
                                    (and (pair? v) (eq? (car v) 'if) (= 4 (length v)) (eq? (cadddr v) #f) (pair? (caddr v)) (eq? (car (caddr v)) 'make-hashtable)))
                                (list (car b) `(make-table (quote ,(car b))))
                                b)))
                        kept)])
         (if (null? kept) body `(let ,kept ,body))))]
    [else
     (let* ([x (map simplify x)] [f (car x)])
       (cond
         ;; (field-ref record 'name where)
         [(and (equal? f '(lib field-ref)) (pair? (caddr x))) (list 'field (cadr x) (cadr (caddr x)))]
         [(and (symbol? f) (hashtable-ref accessors f #f)) => (lambda (name) (list 'field (cadr x) name))]
         ;; a record field's default, kept by moi as a function of no arguments
         [(and (pair? f) (eq? (car f) 'lib) (null? (cdr x)) (made? (cadr f)) (hashtable-ref gens (cadr f) #f))
          => default-of]
         [(and (symbol? f) (null? (cdr x)) (made? f) (let ([g (hashtable-ref gens f #f)]) (and g (#%$top-level-bound? g) g))) => default-of]
         ;; (filter folder? xs), of a function by its name
         [(and (memq f '(filter for-each remp find exists for-all map)) (= 3 (length x)) (or (and (memq f '(filter for-each)) (symbol? (cadr x))) (app-function? (cadr x))))
          `(,f ,(simplify `(lambda (item) (,(cadr x) item))) ,(caddr x))]
         ;; (apply (fn [a b] ...) x) and (apply Task x), of a list of so many
         [(and (eq? f 'apply) (= 3 (length x)) (symbol? (caddr x)) (pair? (cadr x)) (eq? (car (cadr x)) 'lambda))
          (simplify `(let ,(map (lambda (p i) (list p `(list-ref ,(caddr x) ,i))) (cadr (cadr x)) (iota (length (cadr (cadr x))))) ,(caddr (cadr x))))]
         [(and (eq? f 'apply) (= 3 (length x)) (symbol? (caddr x)) (symbol? (cadr x)) (hashtable-ref structs (cadr x) #f))
          => (lambda (fields) `(,(cadr x) ,@(map (lambda (i) `(list-ref ,(caddr x) ,i)) (iota (length fields)))))]
         [(memq f '(caddr cadddr)) `(list-ref ,(cadr x) ,(if (eq? f 'caddr) 2 3))]
         ;; (- (length xs) (length (memq x xs))): how far along xs x is
         [(and (eq? f '-) (= 3 (length x)) (pair? (cadr x)) (eq? (car (cadr x)) 'length) (pair? (caddr x)) (eq? (car (caddr x)) 'length)
               (pair? (cadr (caddr x))) (eq? (car (cadr (caddr x))) 'memq) (equal? (cadr (cadr x)) (caddr (cadr (caddr x)))))
          `(index-of ,(cadr (cadr (caddr x))) ,(cadr (cadr x)))]
         ;; (car (cdr (cdr x))), as a pattern taken apart leaves it
         [(and (eq? f 'car) (= 2 (length x)) (let chain ([e (cadr x)] [n 0]) (if (and (pair? e) (eq? (car e) 'cdr) (= 2 (length e))) (chain (cadr e) (+ n 1)) (and (> n 0) (cons e n)))))
          => (lambda (c) `(list-ref ,(car c) ,(cdr c)))]
         [(and (eq? f 'list-ref) (= 3 (length x)) (integer? (caddr x)) (pair? (cadr x)) (eq? (car (cadr x)) 'cdr) (= 2 (length (cadr x))))
          (simplify `(list-ref ,(cadr (cadr x)) ,(+ 1 (caddr x))))]
         ;; (view/canvas key painter): an element that is nothing but what is painted
         [(and (equal? f '(lib canvas)) (= 3 (length x)) (pair? (caddr x)) (eq? (car (caddr x)) 'lambda))
          `((lib paint) ,(caddr x) ((lib canvas-leaf) ,(cadr x)))]
         ;; (view/canvas key painter), the painter a function of the app's by name: written out where it paints
         [(and (equal? f '(lib canvas)) (= 3 (length x)) (symbol? (caddr x)) (memq (hashtable-ref kinds (caddr x) #f) '(fn inline))
               (= 2 (length (hashtable-ref params-of (caddr x) '()))))
          `((lib paint) (lambda ,(hashtable-ref params-of (caddr x) #f) ,(hashtable-ref bodies (caddr x) #f)) ((lib canvas-leaf) ,(cadr x)))]
         ;; a vector written out is a list here, where all in it is of one kind
         [(eq? f 'vector) (cons 'vector-of (cdr x))]
         ;; (apply format "~d-~d" xs), of a list the app holds: each of xs where the text asks
         [(and (eq? f 'apply) (= 4 (length x)) (eq? (cadr x) 'format) (string? (caddr x))
               (or (symbol? (cadddr x)) (and (pair? (cadddr x)) (eq? (car (cadddr x)) 'field))))
          (let ([n (let count ([cs (string->list (caddr x))])
                     (cond [(null? cs) 0]
                           [(char=? (car cs) #\~)
                            (let skip ([cs (cdr cs)])   ; ~2,'0d: what is between is how it is written
                              (cond [(null? cs) 0] [(memv (car cs) '(#\~ #\%)) (count (cdr cs))]
                                    [(char-alphabetic? (car cs)) (+ 1 (count (cdr cs)))]
                                    [(char=? (car cs) #\') (if (pair? (cdr cs)) (skip (cddr cs)) 0)]
                                    [else (skip (cdr cs))]))]
                           [else (count (cdr cs))]))])
            `(format ,(caddr x) ,@(map (lambda (i) `(list-ref ,(cadddr x) ,i)) (iota n))))]
         ;; (apply format "~a ~a" (vector->list v)): each of v where the text asks
         [(and (eq? f 'apply) (= 4 (length x)) (eq? (cadr x) 'format) (string? (caddr x)) (pair? (cadddr x)) (eq? (car (cadddr x)) 'vector->list) (symbol? (cadr (cadddr x))))
          (let ([n (let count ([cs (string->list (caddr x))])
                     (cond [(or (null? cs) (null? (cdr cs))) 0] [(and (char=? (car cs) #\~) (memv (cadr cs) '(#\~ #\%))) (count (cddr cs))]
                           [(char=? (car cs) #\~) (+ 1 (count (cdr cs)))] [else (count (cdr cs))]))])
            `(format ,(caddr x) ,@(map (lambda (i) `(vector-ref ,(cadr (cadddr x)) ,i)) (iota n))))]
         ;; (fold-right (fn [entry found] (if (match? entry) (cons (row entry) found) found)) '() entries):
         ;; those that match, in their order, and what is wanted of each
         [(and (eq? f 'fold-right) (= 4 (length x)) (equal? (caddr x) '(quote ())) (pair? (cadr x)) (eq? (car (cadr x)) 'lambda) (= 2 (length (cadr (cadr x))))
               (let ([b (caddr (cadr x))] [acc (cadr (cadr (cadr x)))])
                 (and (pair? b) (eq? (car b) 'if) (= 4 (length b)) (eq? (cadddr b) acc) (pair? (caddr b)) (eq? (car (caddr b)) 'cons) (eq? (caddr (caddr b)) acc)
                      (not (memq acc (free (cadr b)))) (not (memq acc (free (cadr (caddr b))))))))
          (let* ([e (car (cadr (cadr x)))] [b (caddr (cadr x))])
            `(map (lambda (,e) ,(cadr (caddr b))) (filter (lambda (,e) ,(cadr b)) ,(cadddr x))))]
         ;; (lazy-column key items key-of card extent): a row's view by its name
         [(and (equal? f '(lib lazy-column)) (>= (length x) 5) (symbol? (list-ref x 4)) (eq? (hashtable-ref kinds (list-ref x 4) #f) 'view))
          (let ([ps (hashtable-ref params-of (list-ref x 4) #f)])
            (simplify `(,@(list-head x 4) (lambda ,ps (,(list-ref x 4) ,@ps)) ,@(list-tail x 5))))]
         ;; (database/transaction db (fn [] ...)): what it does is a function of its own
         [(and (equal? f '(lib db/transaction)) (= 3 (length x)) (thunk? (caddr x)) inside
               (not (and (pair? (caddr (caddr x))) (symbol? (car (caddr (caddr x)))) (memq (hashtable-ref kinds (car (caddr (caddr x))) #f) '(fn)))))
          `(,f ,(cadr x) ,(lift! 'transaction (caddr x)))]
         ;; a list with a view's name: what it is of is asked for once
         ;; one whose rows are measured keeps what it measured while what the memo is of is the same
         [(and (equal? f '(lib memo)) (thunk? (cadddr x)) (lib-head? (caddr (cadddr x)) 'lazy-column) (= 6 (length (caddr (cadddr x))))
               (lib-head? (list-ref (caddr (cadddr x)) 5) 'estimated-height))
          `((lib keyed) ,(cadr x) ((lib revised) ,(caddr x) ,(caddr (cadddr x))))]
         [(and (equal? f '(lib memo)) (thunk? (cadddr x))) `((lib keyed) ,(cadr x) ,(caddr (cadddr x)))]
         ;; ((if by? scroll-by scroll-to) amount token el)
         [(and (pair? f) (eq? (car f) 'if) (equal? (cddr f) '((lib scroll-by) (lib scroll-to)))) `((lib scroll-request) ,(cadr f) ,@(cdr x))]
         [(member f '((lib scroll-by) (lib scroll-to))) `((lib scroll-request) ,(equal? f '(lib scroll-by)) ,@(cdr x))]
         ;; ((case kind [(editor) editor] [else organize]) s w)
         [(and (pair? f) (eq? (car f) 'if) (= 4 (length f)) (app-function? (caddr f)))
          `(if ,(cadr f) ,(simplify (cons (caddr f) (cdr x))) ,(simplify (cons (cadddr f) (cdr x))))]
         ;; (reduce s (list key)): a message whose tag is told as the app runs
         [(and (symbol? f) (eq? (hashtable-ref kinds f #f) 'event) (= 3 (length x)) (pair? (caddr x)) (eq? (car (caddr x)) 'list) (= 2 (length (caddr x))) (symbol? (cadr (caddr x))))
          `(,f ,(cadr x) (message-of ,(cadr (caddr x))))]
         ;; (state/extend-effects [next (step ...)] body), as its macro leaves
         ;; it: next bound, its effects asked for first, then the body's own
         [(and (equal? f '(lib receive-update)) (= 3 (length x)) (thunk? (cadr x)) (pair? (caddr x)) (eq? (car (caddr x)) 'lambda) (= 2 (length (cadr (caddr x)))))
          (let* ([names (cadr (caddr x))] [body (caddr (caddr x))])
            (if (and (pair? body) (eq? (car body) 'values) (eq? (cadr body) (car names)))
                (caddr (cadr x))
                (simplify `(let ([,(car names) ,(caddr (cadr x))]) ,body))))]
         [(and (eq? f 'values) (= 3 (length x)) (commands (caddr x) '()))
          => (lambda (effects) `((lib with-effects) ,(cadr x) ,@effects))]
         ;; (let-values [[a b c] (f ...)] body), of a function written out here: its
         ;; values are what body calls a, b and c
         [(and (eq? f 'call-with-values) (= 3 (length x)) (thunk? (cadr x)) (pair? (caddr x)) (eq? (car (caddr x)) 'case-lambda)
               (list? (car (cadr (caddr x)))))
          (let* ([clause (cadr (caddr x))] [names (car clause)] [body (cadr clause)])
            (let push ([e (caddr (cadr x))])
              (cond [(and (pair? e) (eq? (car e) 'values) (= (length (cdr e)) (length names))) (simplify `(let ,(map list names (cdr e)) ,body))]
                    [(and (pair? e) (eq? (car e) 'let))
                     (let* ([renames (map (lambda (b) (cons (car b) (fresh (car b)))) (cadr e))])
                       `(let ,(map (lambda (b r) (list (cdr r) (cadr b))) (cadr e) renames) ,(push (subst (caddr e) renames))))]
                    [(and (pair? e) (eq? (car e) 'if) (= 4 (length e))) `(if ,(cadr e) ,(push (caddr e)) ,(push (cadddr e)))]
                    [else (fail "values of something that is not written out here: " e)])))]
         [(slide-of x) => values]
         [(and (pair? f) (eq? (car f) 'lambda) (= (length (cadr f)) (length (cdr x))))
          (simplify `(let ,(map list (cadr f) (cdr x)) ,(caddr f)))]
         [(and (pair? f) (memq (car f) '(if let)) (made-function? f)) (simplify (apply-made f (cdr x)))]
         ;; whether a function that is made is there
         [(and (eq? f 'if) (= 4 (length x)) (pair? (cadr x)) (memq (car (cadr x)) '(if let lambda)) (made-function? (cadr x)))
          (simplify `(if ,(made-there (cadr x)) ,@(cddr x)))]
         [(and (eq? f 'if) (= 4 (length x)) (eq? (caddr x) #t) (eq? (cadddr x) #f) (pair? (cadr x)) (memq (car (cadr x)) '(pair? null? not eq? equal? string=? = < > <= >=))) (cadr x)]
         [(and (eq? f 'if) (= 4 (length x)) (boolean? (cadr x))) (if (cadr x) (caddr x) (cadddr x))]
         [(and (eq? f 'if) (= 4 (length x)) (pair? (cadr x)) (eq? (car (cadr x)) 'if) (= 4 (length (cadr x))) (eq? (cadddr (cadr x)) #f) (element-call? (caddr (cadr x))))
          `(if ,(cadr (cadr x)) ,@(cddr x))]
         ;; what is left of a test whose answer was known: nothing either way, or the other of an or
         [(and (eq? f 'if) (= 4 (length x)) (eq? (caddr x) #f) (eq? (cadddr x) #f) (not (heavy? (cadr x)))) #f]
         [(and (eq? f 'not) (boolean? (cadr x))) (not (cadr x))]
         [(and (eq? f 'pair?) (eq? (cadr x) #f)) #f]
         [(and (eq? f 'or-else) (eq? (caddr x) #t) (not (heavy? (cadr x)))) #t]
         [(and (eq? f 'or-else) (eq? (cadr x) #f)) (caddr x)]
         ;; (((state/event-fn :filter) item): the message it makes
         [(and (pair? f) (lib-head? f 'event-fn) (quoted? (cadr f))) `(list ,@(cdr f) ,@(cdr x))]
         [(and (symbol? f) (eq? (hashtable-ref kinds f #f) 'inline))
          (simplify `(let ,(map list (hashtable-ref params-of f #f) (cdr x)) ,(hashtable-ref bodies f #f)))]
         [else x]))]))
(define (body-of forms)
  (let* ([forms (map simplify forms)]
         [forms (let loop ([xs forms]) (cond [(null? (cdr xs)) xs] [(or (check? (car xs)) (equal? (car xs) '(void))) (loop (cdr xs))] [else (cons (car xs) (loop (cdr xs)))]))])
    (if (null? (cdr forms)) (car forms) (cons 'begin forms))))

;; A body, with the names in scope around it
(define (expand-body params body)
  (let ([x (lengthened (plain (expand `(lambda ,params (moi-form ,body ())) env)))])
    (unless (and (pair? x) (eq? (car x) 'lambda)) (fail "unexpected expansion: " x))
    (fluid-let ([around (cadr x)]) (body-of (cddr x)))))
;; A view's body as moi's defview leaves it: the key its first element
;; takes is the view's name
(define (expand-view form)
  (let ([x (lengthened (plain (expand `(moi-form ,form ()) env)))] [name (cadr form)] [params (caddr form)])
    (let ([found (let find ([x x])
                   (cond [(not (pair? x)) #f]
                         [(and (eq? (car x) 'lambda) (pair? (cddr x)) (pair? (caddr x)) (eq? (car (caddr x)) 'let)
                               (equal? (map car (cadr (caddr x))) '(result)))
                          x]
                         [else (or (find (car x)) (find (cdr x)))]))])
      (unless found (fail "unexpected expansion of view " name))
      (let ([body (cadr (car (cadr (caddr found))))] [given (cadr found)])
        (fluid-let ([around given]) (simplify (if (= (length given) (+ 1 (length params)))
                      (subst body (list (cons (car given) `(quote ,(string->symbol (format "view/~a" name))))))
                      body)))))))

;; ---- types ----

;; A field that starts as #f is a bool until something else is put in it,
;; when it is an optional; one that starts as '() is a list of what is put in it
(define (field-type t)
  (cond [(eq? t 'maybe) "bool"] [(eq? t 'nil) (fail "a list field is never given anything: say its type in port.inc")] [else t]))
(define (ends? t suffix) (let ([n (string-length t)] [m (string-length suffix)]) (and (>= n m) (string=? (substring t (- n m) n) suffix))))

;; (layout/y safe), a side of some bounds
(define (side? x) (and (pair? x) (member (car x) '((lib x) (lib y) (lib width) (lib height))) (= 2 (length x))))
;; The types of what a loop goes round with: what each starts as, and what it
;; is given when it goes round
(define (loop-types x locals)
  (let* ([name (cadr x)] [vars (map car (caddr x))])
    (let settle ([ts (map (lambda (b) (type-of (cadr b) locals)) (caddr x))])
      (let ([next ts])
        (let walk ([b (cadddr x)] [locals (append (map cons vars ts) locals)])
          (when (and (pair? b) (not (memq (car b) '(quote lib))))
            (cond [(and (eq? (car b) name) (list? b) (= (length (cdr b)) (length vars)))
                   (set! next (map (lambda (t a) (let ([u (try (lambda () (type-of a locals)))]) (cond [(and u (width t) (width u)) (join-types t u)] [(and u (string=? t "nil") (ends? u "[]")) u] [else t]))) next (cdr b)))]
                  [(eq? (car b) 'let)
                   (walk (caddr b) (append (filter values (map (lambda (e) (let ([t (try (lambda () (type-of (cadr e) locals)))]) (and t (cons (car e) t)))) (cadr b))) locals))]
                  [(list? b) (for-each (lambda (e) (walk e locals)) b)])))
        (if (equal? next ts) ts (settle next))))))
(define (loop-locals x locals) (append (map cons (map car (caddr x)) (loop-types x locals)) locals))
;; AETHER_DEBUG: what was being typed when it failed, innermost first
(define typing '())
(define debug? (getenv "AETHER_DEBUG"))
(define (type-of x locals)
  (if debug? (fluid-let ([typing (cons x typing)]) (type-of* x locals)) (type-of* x locals)))
(define (type-of* x locals)
  (define (with-params names ts) (append (map cons names ts) locals))
  (cond
    [(and (integer? x) (exact? x)) "int"] [(number? x) "float"] [(string? x) "string"] [(boolean? x) "bool"]
    [(symbol? x) (cond [(assq x locals) => cdr] [(hashtable-ref types x #f)] [else (fail "no type for " x ": say it in port.inc")])]
    [(char? x) "char"]
    [(pair? x)
     (let ([f (car x)])
       (cond
         [(eq? f 'quote) (cond [(symbol? (cadr x)) "string"] [(null? (cadr x)) "nil"]
                               [(catalog? (cadr x)) "string[]"]
                               [(and (vector? (cadr x)) (not (for-all number? (vector->list (cadr x)))) (not (for-all string? (vector->list (cadr x))))) "Datum"]
                               [(and (pair? (cadr x)) (for-all vector? (cadr x))) "Datum[]"]
                               [(vector? (cadr x)) (type-of (list 'quote (vector->list (cadr x))) locals)]
                               [(for-all number? (cadr x)) (if (for-all (lambda (n) (and (integer? n) (exact? n))) (cadr x)) "int[]" "float[]")]
                               [(and (not (for-all string? (cadr x))) (for-all (lambda (d) (or (string? d) (number? d) (boolean? d))) (cadr x))) "Datum"]
                               [(and (pair? (car (cadr x))) (for-all (lambda (p) (and (list? p) (for-all number? p))) (cadr x))) "float[][]"]
                               [(pair? (car (cadr x))) "FieldError[]"] [(for-all string? (cadr x)) "string[]"] [else "Msg"])]
         ;; a function that is a value: asking it, or taking the next record
         [(and (symbol? f) (null? (cdr x)) (assq f locals))
          => (lambda (e) (cond [(string=? (cdr e) "fn") "bool"] [(string=? (cdr e) "moi_csv.Reader") "string[]?"] [else (fail "no type for " x)]))]
         [(word-of f) => cadddr]
         [(and (symbol? f) (eq? (hashtable-ref kinds f #f) 'def) (equal? (hashtable-ref types f #f) "moi_forms.Rule")) "string?"]
         [(eq? f 'message-of) "Msg"]
         [(memq f '(list-tail list-head remq remove)) (bare (type-of (if (memq f '(remq remove)) (caddr x) (cadr x)) locals))]
         [(eq? f 'substq) (type-of (cadddr x) locals)]
         [(memq f '(index-of random)) "int"]
         [(memq f '(string-downcase)) "string"]
         [(memq f '(string-ci=? string-ci<? string<? real? file-regular? char-ci=?)) "bool"]
         [(eq? f 'assoc) (string-append (elem (type-of (caddr x) locals)) "?")]
         [(and (eq? f 'fold-right) (= 4 (length x)) (pair? (cadr x)) (eq? (car (cadr x)) 'lambda) (= 2 (length (cadr (cadr x)))))
          (let* ([ps (cadr (cadr x))] [e (elem (type-of (cadddr x) locals))] [first (type-of (caddr x) locals)]
                 [t (type-of (caddr (cadr x)) (with-params ps (list e first)))])
            (if (string=? first "nil") (type-of (caddr (cadr x)) (with-params ps (list e t))) (join-types first t)))]
         [(eq? f 'make-table) (string-append "Table<" (hashtable-ref table-types (cadr (cadr x)) "?") ">")]
         [(and (eq? f 'hashtable-ref) (table-type? (type-of (cadr x) locals))) (string-append (table-holds (type-of (cadr x) locals)) "?")]
         [(asks-record f) "bool"]
         [(eq? f 'msg-is) "bool"]
         [(eq? f 'msg-part)
          (let ([ts (hashtable-ref tags (cadr (caddr x)) #f)])
            (if (and ts (< (cadddr x) (length ts))) (list-ref ts (cadddr x)) (fail "nothing says what the message " (cadr (caddr x)) " carries")))]
         ;; a vector of things that differ is Scheme's data; of one kind, a list
         [(eq? f 'vector-of)
          (let ([ts (map (lambda (a) (if (eq? a #f) "false" (settled (type-of a locals)))) (cdr x))])
            (if (and (pair? ts) (for-all (lambda (t) (string=? t (car ts))) ts) (not (string=? (car ts) "Datum"))) (string-append (car ts) "[]") "Datum"))]
         [(memq f '(vector-copy)) (type-of (cadr x) locals)]
         ;; (memv #\@ (string->list s)): whether the character is in the text
         [(and (eq? f 'memv) (char? (cadr x)) (pair? (caddr x)) (eq? (car (caddr x)) 'string->list)) "bool"]
         [(memq f '(vector? char-numeric? string->symbol)) (if (eq? f 'string->symbol) "string" "bool")]
         [(eq? f 'vector-length) "int"]
         [(eq? f 'string-foldcase) "string"]
         [(equal? f '(lib nav/start)) "Nav"]
         [(equal? f '(lib nav/restore)) "Nav"]
         [(equal? f '(lib i18n/orient)) (type-of (caddr x) locals)]
         [(memq f '(open-input-string)) "Source"]
         [(equal? f '(lib db/query)) "Datum[]"]
         [(equal? f '(lib db/execute!)) "int"]
         [(equal? f '(lib db/transaction)) (type-of (caddr (caddr x)) locals)]
         [(eq? f 'string->list) "char[]"]
         [(memq f '(string? symbol? pair? eof-object? char-whitespace? list? boolean? fixnum? exists char=? char<=? hashtable-contains?)) "bool"]
         [(eq? f 'read) "Datum"]
         [(eq? f 'make-eqv-hashtable) "int[]"]
         [(memq f '(time-second make-time)) "long"]
         [(memq f '(date-year date-month date-day date-week-day)) "int"]
         [(and (eq? f 'list-ref) (integer? (caddr x)) (tuple-of (type-of (cadr x) locals))) => (lambda (ts) (list-ref ts (caddr x)))]
         [(memq f '(list-ref vector-ref)) (elem (type-of (cadr x) locals))]
         [(eq? f 'cdar) "string"]
         [(eq? f 'last-pair) (type-of (cadr x) locals)]
         [(eq? f 'append) (fold-left join-types "nil" (map (lambda (a) (type-of a locals)) (cdr x)))]
         [(eq? f 'list-sort) (type-of (caddr x) locals)]
         [(eq? f 'find) (string-append (if (element-search? x) "int" (elem (type-of (caddr x) locals))) (if (element-search? x) "" "?"))]
         [(memq f '(floor ceiling exact ash bitwise-and)) "int"]
         [(eq? f 'round) "float"]
         [(eq? f 'abs) (type-of (cadr x) locals)]
         [(memq f '(set! for-each hashtable-set! write newline)) "void"]
         [(eq? f 'codes) "int[]"]
         [(eq? f 'code-at) "char"]
         [(memq f '(open-output-string open-bytes)) "ptr"]
         [(eq? f 'get-output-string) "string"]
         [(eq? f 'take-bytes) "byte[]"]
         [(eq? f 'open-bytevector-input-port) "byte[]"]
         [(equal? x '(time-second (current-time))) "long"]
         [(eq? f '$guard) (either (append (if (eq? (handled x) #f) '("false") (alternatives (type-of (handled x) (guard-locals x locals)))) (alternatives (type-of (caddr (cadddr x)) locals))))]
         [(eq? f 'lambda) "fn"]
         ;; one of the choices a control offers, (key . "what it is called"), and what one of a key is called
         [(and (memq f '(car cdr)) (= 2 (length x)) (equal? (try (lambda () (type-of (cadr x) locals))) "FieldError")) "string"]
         [(and (eq? f 'cdr) (= 2 (length x)) (pair? (cadr x)) (eq? (car (cadr x)) 'assq) (= 3 (length (cadr x)))
               (equal? (try (lambda () (type-of (caddr (cadr x)) locals))) "FieldError[]")) "string"]
         [(memq f '(car cadr)) 
          (let ([t (settled (type-of (cadr x) locals))])
            (cond [(string=? (bare t) "Msg") "string"] [(string=? t "Selection?") "Document"] [(string=? (bare t) "Pair") "float"]
                  [(pair-type? (bare t)) (if (eq? f 'car) (car (pair-types (bare t))) (fail "the second of a pair: " x))]
                  [(tuple-of t) => (lambda (ts) (if (eq? f 'car) (car ts) (cadr ts)))]
                  [(and (union? t) (member "Msg" (alternatives t))) (if (eq? f 'car) "string" "Datum")]
                  [(and (union? t) (find (lambda (a) (ends? a "[]")) (alternatives t))) => elem-of]
                  [else (elem t)]))]
         [(and (eq? f 'cdr) (tuple-of (type-of (cadr x) locals)))
          => (lambda (ts) (if (and (pair? (cdr ts)) (for-all (lambda (t) (string=? t (cadr ts))) (cddr ts))) (string-append (cadr ts) "[]") "Datum"))]
         [(eq? f 'cdr) (let ([t (bare (type-of (cadr x) locals))]) (cond [(string=? t "Pair") "float"] [(string=? t "Datum") "Datum"] [(pair-type? t) (cadr (pair-types t))] [else t]))]
         ;; two numbers together are a pair, as are two things that differ; anything put before a list is a list
         [(eq? f 'cons)
          (let ([t (bare (type-of (caddr x) locals))] [a (type-of (cadr x) locals)])
            (cond [(and (width t) (width a)) "Pair"]
                  [(string=? t "nil") (string-append a "[]")]
                  [(and (ends? t "[]") (not (union? t))) t]
                  [else (pair-of a t)]))]
         [(eq? f 'lib) (if (memq (cadr x) '(night day high-contrast)) "Theme" (fail "no type for " x))]
         [(and (equal? f '(lib inset)) (memv (length x) '(3 6))) "Bounds"]
         [(eq? f 'or-else)
          (let* ([t (type-of (cadr x) locals)] [rest (and (ends? t "?") (try (lambda () (type-of (caddr x) locals))))])
            (cond [(and rest (ends? rest "?")) rest] [(and rest (width rest) (width (bare t))) (join-types (bare t) rest)] [else (bare t)]))]
         [(equal? f '(lib with-effects)) (type-of (cadr x) locals)]
         [(memq f '(for-all string=? zero? odd? even? member)) "bool"]
         [(memq f '(mod div modulo)) (if (exists (lambda (a) (string=? (type-of a locals) "long")) (cdr x)) "long" "int")]
         [(memq f '(string-length char->integer)) "int"]
         [(memq f '(string-upcase with-output-to-string)) "string"]
         [(eq? f 'string-ref) "char"]
         [(equal? x '(void)) "void"]
         [(memq f '(display)) "void"]
         ;; what a loop gives, by the ways out of it: going round again gives nothing yet
         [(loop? x) (type-of (cadddr x) (loop-locals x locals))]
         [(eq? f 'typed) (cadr x)]
         [(and (eq? f 'field) (let ([t (bare (type-of (cadr x) locals))]) (and (union? t) (record-with t (caddr x)))))
          => (lambda (name) (type-of `(field (typed ,(symbol->string name) ,(cadr x)) ,(caddr x)) locals))]
         [(eq? f 'field)
          (let* ([t (type-of (cadr x) locals)] [fields (fields-of t)])
            (field-type (or (cdr (or (assq (caddr x) fields) (fail t " has no field " (caddr x)))) (fail "no type for " t "'s " (caddr x) ": say it in port.inc"))))]
         [(eq? f 'let) (type-of (caddr x) (append (asked-in (cadr x)) (map (lambda (b) (cons (car b) (binding-type b (caddr x) locals))) (cadr x)) locals))]
         [(eq? f 'begin) (type-of (car (last-pair x)) locals)]
         [(memq f '(format string-append number->string)) "string"]
         [(or (memq f '(+ - * add1 sub1 max min)) (equal? f '(lib clamp)))
          (fold-left join-types "int" (map (lambda (a) (let ([t (type-of a locals)]) (if (width t) t "int"))) (cdr x)))]
         ;; moi's / is exact, and rarely whole
         [(eq? f '/) "float"]
         [(memq f '(= < > <= >= not eq? eqv? equal? null? positive? negative?)) "bool"]
         [(eq? f 'length) "int"]
         [(eq? f 'iota) "int[]"]
         [(eq? f 'list->vector) (type-of (cadr x) locals)]
         ;; one or the other: of two that differ, what may be either
         [(eq? f 'if)
          (let ([a (try (lambda () (type-of (caddr x) (narrowed (cadr x) #t locals))))]
                [b (if (equal? (cadddr x) '(void)) #f (try (lambda () (type-of (cadddr x) (narrowed (cadr x) #f locals)))))]
                [number? (lambda (t) (member t '("int" "float" "long")))])
            (cond [(not a) (or b (if (equal? (cadddr x) '(void)) "void" (type-of (caddr x) locals)))]
                  [(not b) a]
                  [(eq? (caddr x) #f) (if (string=? b "bool") b (either (append (alternatives b) '("false"))))]
                  [(and (eq? (cadddr x) #f) (string=? a "Datum") (not (and (pair? (caddr x)) (eq? (car (caddr x)) '$guard)))) "bool"]
                  [(eq? (cadddr x) #f) (if (string=? a "bool") a (either (append (alternatives a) '("false"))))]
                  [(and (number? a) (number? b)) (join-types a b)]
                  [(under-alias a b) => values]
                  [(or (string=? a b) (member a '("void")) (string=? b "nil") (string=? b "void")) a]
                  [(or (string=? a "Datum") (string=? b "Datum")) "Datum"]
                  [(string=? a "nil") b]
                  [else (either (append (alternatives a) (alternatives b)))]))]
         [(eq? f 'list)
          (if (and (pair? (cdr x)) (pair? (cadr x)) (eq? (car (cadr x)) 'quote) (symbol? (cadr (cadr x)))) "Msg"
              ;; a list of things that differ is a list of just so many
              (let ([ts (map (lambda (a) (let ([t (settled (type-of a locals))]) (if (and sona-ways? (ends? t "?") (struct-name? (bare t))) (bare t) t))) (cdr x))])
                (if (for-all (lambda (t) (string=? t (car ts))) ts) (string-append (car ts) "[]")
                    (one-of (list (string-append "(" (join ts ";") ")"))))))]
         [(memq f '(filter remp)) (type-of (caddr x) locals)]
         [(eq? f 'reverse) (type-of (cadr x) locals)]
         [(and (eq? f 'map) (pair? (cadr x)) (eq? (car (cadr x)) 'lambda))
          (string-append (settled (type-of (caddr (cadr x)) (with-params (cadr (cadr x)) (map (lambda (xs) (elem (type-of xs locals))) (cddr x))))) "[]")]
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
                                     (or (types-given f) (fail f " is never called: no types for what it takes"))))])
                (let ([t (if (string=? t "void?") "void" t)])
                  (hashtable-set! types f t) (set! told (cons f told)) t)))]
         [(element-call? x) "El"]
         [else (fail "no type for " x)]))]
    [else (fail "no type for " x)]))

;; What moi_ui.ae's own words give
(define lib-types
  '(((lib event-fn) . "Msg") ((lib backdrop) . "void") ((lib backdrop-layer) . "void") ((lib perform) . "void") ((lib cancel-work) . "void") ((lib after) . "void") ((lib every) . "void") ((lib cancel) . "void")
    ((lib translate) . "void") ((lib scale) . "void") ((lib rotate) . "void") ((lib opacity) . "void") ((lib clip) . "void") ((lib label) . "void")
    ((lib rounded-rect) . "void") ((lib fill-path) . "void") ((lib image) . "void") ((lib shadow) . "void")
    ((lib spring) . "Curve") ((lib tween) . "Curve") ((lib derive) . "Theme") ((lib night) . "Theme") ((lib day) . "Theme")
    ((lib forms/errors) . "moi_forms.FieldError[]") ((lib sound/load) . "int?") ((lib forms/satisfies) . "moi_forms.Rule") ((lib pressed) . "int")
    ((lib keep-awake!) . "bool") ((lib grapheme-count) . "int") ((lib node-bounds) . "Bounds") ((lib measure-text) . "Bounds")
    ((lib node-theme) . "Theme") ((lib linear-gradient) . "int") ((lib radial-gradient) . "int")
    ((lib window/paint!) . "bool") ((lib marquee) . "float?") ((lib make-scope) . "Scope") ((lib create) . "Channel") ((lib send!) . "bool") ((lib cancelled?) . "bool")))
;; Words of moi_ui.ae's and of the packages here that say just what moi's do:
;; moi's, theirs, what they take and what they give
(define words
  '((forms/trim "moi_forms.trim" ("string") "string") (forms/max-length "moi_forms.max_length" ("int" "string") "moi_forms.Rule")
    (forms/required "moi_forms.required" ("string") "moi_forms.Rule") (forms/optional "moi_forms.optional" ("moi_forms.Rule") "moi_forms.Rule")
    (sound/unload! "moi_sound.unload" ("int") "void")
    (preferences-directory "preferences_directory" ("string") "string")
    (bounds "bounds" ("float" "float" "float" "float") "Bounds") (measure-text "measure_text" ("float" "string" "string") "Bounds")
    (fit-text "fit_text" ("string" "float" "string" "float") "string")
    (rounded-rect "canvas_rounded_rect" ("Bounds" "float" "int") "void") (fill-path "canvas_fill_path" ("float[][]" "int") "void")
    (image "canvas_image" ("string" "Bounds") "void") (shadow "canvas_shadow" ("Bounds" "float" "float" "int") "void")
    (root-animation "root_animation" ("tree" "string") "float") (animated "animated" ("int" "string") "float")
    (interaction "interaction" ("tree" "int") "string") (pressed "pressed_element" ("tree") "int") (reduced-motion? "reduced_motion" ("tree") "bool")
    (node-name "node_name" ("int") "string") (scroll-position "scroll_position" ("int") "float") (scroll-limit "scroll_limit" ("int") "float")
    (documents/locator "locator" ("Document") "string") (documents/folder? "is_folder" ("Document") "bool")
    (documents/children "children" ("Document") "Document[]?") (documents/read-bytes "read_bytes" ("Document") "byte[]?")
    (documents/read-text "read_text" ("Document") "string?") (documents/write-bytes! "write_bytes" ("Document" "byte[]") "bool")
    (documents/write-text! "write_text" ("Document" "string") "bool") (documents/open! "open_document" ("string[]") "bool")
    (documents/save! "save_document" ("string") "bool") (documents/folder! "choose_folder" () "bool")
    (documents/selection "selection" () "Selection?")
    (window/primary "primary_window" () "int") (window/title! "window_title" ("int" "string") "bool")
    (window/open! "open_window" ("string" "int" "int") "int?") (window/close! "close_window" ("int") "bool")
    (supports? "supports" ("string") "bool")
    (clipboard/write-text! "clipboard_write_text" ("string") "bool")
    (color "theme_tone" ("Theme" "string") "int") (type-size "theme_type_size" ("Theme" "string") "float") (radius "theme_radius" ("Theme" "string") "float")
    (node-theme "node_theme" ("int") "Theme") (hovered "hovered_element" ("tree") "int") (focused "focused_element" ("tree") "int")
    (battery "battery" () "int?") (accelerometer "accelerometer" () "float[]?") (close-sensor "close_sensor" () "void") (log-line "log_line" ("string") "void")
    (rectangle "canvas_rectangle" ("Bounds" "int") "void")
    (nav/screen "nav_screen" ("string" "Datum" "Datum") "Visit")
    (nav/current "nav_current" ("Nav") "Visit") (nav/state "nav_state" ("Visit") "Datum") (nav/name "nav_name" ("Visit") "string")
    (nav/argument "nav_argument" ("Visit") "Datum") (nav/id "nav_id" ("Visit") "int")
    (nav/push "nav_push" ("Nav" "Visit") "Nav") (nav/back "nav_back" ("Nav") "Nav") (nav/set-state "nav_set_state" ("Nav" "Datum") "Nav")
    (nav/handle "nav_handle" ("Nav" "Msg") "Nav") (nav/gesture "nav_gesture" ("Nav" "Msg") "Nav")
    (nav/snapshot "nav_snapshot" ("Nav") "Datum") (nav/transition "nav_transition" ("Nav") "string")
    (nav/link-parts "nav_link_parts" ("string" "string") "string[]?")
    (files/open-root "open_root" ("string") "string")
    ;; moi/camera, which is a stand-in here: no camera is opened
    (camera/devices "camera_devices" () "CameraDevice[]") (camera/device-position "camera_device_position" ("CameraDevice") "string")
    (camera/device-name "camera_device_name" ("CameraDevice") "string") (camera/device-id "camera_device_id" ("CameraDevice") "int")
    (camera/open! "camera_open" ("CameraDevice") "string") (camera/status "camera_status" () "string") (camera/update! "camera_update" () "bool")
    (camera/close! "camera_close" () "void") (camera/width "camera_width" () "int") (camera/height "camera_height" () "int")
    (camera/preview "camera_preview" ("Bounds") "bool") (camera/save! "camera_save" ("string" "string") "void")
    (scale-text "scaled_theme" ("Theme" "float") "Theme") (high-contrast? "high_contrast" () "bool") (text-scale "text_scale" () "float")
    (i18n/translate "moi_i18n.translate" ("string[]" "string" "string") "string")
    (previous-grapheme "previous_grapheme" ("string" "int") "int") (focus-visible? "focus_visible" ("tree") "bool")
    (swatches/ramp "moi_swatches.ramp" ("int") "int[]") (swatches/hex-color "moi_swatches.hex_color" ("int") "string")
    (csv/reader "moi_csv.reader" ("byte[]" "char" "fn") "moi_csv.Reader")
    (csv/write-safe-row! "moi_csv.write_safe_row" ("ptr" "string[]") "void")
    (csv/csv-error? "" ("moi_csv.CsvError?") "bool") (csv/row-number "" ("moi_csv.CsvError?") "int") (csv/column-number "" ("moi_csv.CsvError?") "int")
    (dt/utc "moi_datetime.utc()" #f "moi_datetime.Zone")
    (dt/local-date "moi_datetime.local_date" ("moi_datetime.Zone" "long" "string") "moi_datetime.Date")
    (dt/format-date "moi_datetime.format_date" ("moi_datetime.Date" "string") "string")
    ;; as moi-pdf/bundled has it
    (fonts/load-font "moi_pdf.make_font(asset_bytes(\"packages/moi_pdf/vazirmatn.ttf\"), asset_bytes(\"packages/moi_pdf/metrics.bin\"))" #f "moi_pdf.Font")
    (pdf/write-report "moi_pdf.write_report" ("ptr" "moi_pdf.Font" "string" "string[]" "fn" "fn") "int")
    ;; what Sona asks: the player, by moi-playback's words and moi-mpv's
    (playback/load-file! "moi_playback.load_file" ("string") "bool") (playback/load-asset! "moi_playback.load_asset" ("string") "bool")
    (playback/play! "moi_playback.play" () "bool") (playback/pause! "moi_playback.pause" () "bool") (playback/close! "moi_playback.close" () "void")
    (playback/seek! "moi_playback.seek" ("float") "bool") (playback/speed! "moi_playback.speed" ("float") "bool")
    (playback/volume! "moi_playback.volume" ("float") "bool") (playback/brightness! "moi_playback.brightness" ("float") "bool")
    (playback/fullscreen! "video_fullscreen" ("bool") "bool") (playback/hide-video! "video_hide" () "void")
    (playback/video! "video_box" ("Bounds") "void") (mpv/rounded-video! "video_rounded" ("Bounds" "float") "void")
    (playback/status "moi_playback.status" () "string") (playback/position "moi_playback.position" () "float")
    (playback/duration "moi_playback.duration" () "float") (playback/video-size "video_size" () "Bounds")
    (mpv/player-rate "moi_mpv.rate" () "float") (mpv/player-level "moi_mpv.level" () "float") (mpv/player-muted? "moi_mpv.muted" () "bool")
    (mpv/set-player-muted! "moi_mpv.set_muted" ("bool") "void")
    (mpv/audio-tracks "audio_tracks" () "Pair<int,string>[]") (mpv/subtitle-tracks "subtitle_tracks" () "Pair<int,string>[]")
    (mpv/audio-track "moi_mpv.audio_track" () "int") (mpv/subtitle-track "moi_mpv.subtitle_track" () "int")
    (mpv/select-audio! "moi_mpv.select_audio" ("int") "bool") (mpv/select-subtitle! "moi_mpv.select_subtitle" ("int") "bool")
    (mpv/attach-subtitle! "moi_mpv.attach_subtitle" ("string") "bool")
    (mpv/movie-hash "movie_hash" ("string") "string?") (mpv/relative-document "relative_document" ("string" "string") "string?")
    (mpv/player-keys! "player_keys" ("Datum") "void") (mpv/player-action "player_action" () "string?") (mpv/quit! "player_quit" () "void")
    (session/available? "session_available" () "bool") (session/acquire! "session_acquire" () "bool") (session/end! "session_end" () "void")
    (session/publish! "session_publish" ("string" "string" "string" "string" "float" "float" "float") "bool")
    (session/artwork! "session_artwork" ("float" "byte[]") "void") (session/background! "session_background" () "void")
    (metadata/cover-art "cover_art" ("string" "int") "int?") (metadata/cover-rgba "cover_rgba" ("string" "int") "byte[]?")
    (metadata/display-name "display_name" ("string") "string?")
    (metadata/media-tags "media_tags" ("string") "Part:(string;string;string;float)|false")
    (icons/draw "moi_icons.draw" ("string" "float" "float" "float" "int") "void") (icons/path "moi_icons.path" ("string") "string")
    ;; moi/canvas, moi/window, moi/files and the host, as Sona asks them
    (seconds "seconds_now" () "float")
    (app-version "app_version" () "string?") (platform "platform_name" () "string") (request-quit! "request_quit" () "void")
    (display-scale "display_scale" () "float") (texture-limit "texture_limit" () "int") (transparency? "transparency" () "bool")
    (animation-time "animation_time" ("string") "float")
    (svg "canvas_svg" ("string" "Bounds" "int") "void") (glass "canvas_glass" ("Bounds" "float" "float" "int" "float") "void")
    (backdrop-blur "canvas_backdrop_blur" ("Bounds" "float" "float") "string")
    (fitted-image "canvas_fitted_image" ("Datum" "Bounds" "string") "void") (masked-image "canvas_masked_image" ("Datum" "string" "Bounds" "string") "void")
    (make-bitmap "make_bitmap" ("int" "int" "byte[]") "int") (bitmap? "is_bitmap" ("Datum") "bool") (bitmap-rgba "bitmap_rgba" ("int") "byte[]")
    (image-size "image_size" ("int") "Bounds") (window-size! "window_size" ("int" "int") "void")
    (window/titlebar! "window_titlebar" ("int" "float" "float" "float") "bool") (window/minimum-size! "window_minimum_size" ("int" "int" "int") "void")
    (window/watch! "window_watch" ("bool") "void") (window/watch-drops! "window_watch_drops" ("bool") "void")
    (window/minimize! "window_minimize" ("int") "void") (window/maximize! "window_maximize" ("int") "void") (window/restore! "window_restore" ("int") "void")
    (window/on-top! "window_on_top" ("int" "bool") "void") (window/on-top? "window_is_on_top" ("int") "bool") (window/state "window_state" ("int") "string")
    (files/exists? "root_has" ("string" "string") "bool") (files/read-text "root_read_text" ("string" "string") "string")
    (files/write-text! "root_write_text" ("string" "string" "string") "void") (files/remove-file! "root_remove" ("string" "string") "void")
    (documents/from-path "document_at" ("string") "Document") (documents/name "document_name" ("Document") "string?")
    (documents/retain! "retain_document" ("Document") "bool")
    (clipboard/read-text "clipboard_read_text" () "string?")
    (store/save! "save_prefs" ("tree" "string" "string" "Prefs") "void")))
;; The same for Scheme's own
(define prims
  '((substring "characters" ("string" "int" "int") "string") (string->number "number_of" ("string") "int?")
    (getenv "environment" ("string") "string?") (file-exists? "is_there" ("string") "bool")
    (delete-file "delete_file" ("string") "void") (rename-file "rename_file" ("string" "string") "void")
    (open-input-file "open_source" ("string") "Source")
    (make-date "utc_date" ("int" "int" "int" "int" "int" "int" "int" "int") "long") (date->time-utc "" ("long") "long")
    (time-utc->date "date_at" ("long" "int") "CivilDate") (current-date "date_here" () "CivilDate")
    (sin "math.sin" ("float") "float") (cos "math.cos" ("float") "float") (sqrt "math.sqrt" ("float") "float") (acos "math.acos" ("float") "float")
    (atan "math.atan2" ("float" "float") "float")))
(define said-types '())        ; the names whose type port.inc says
(define said-results '())      ; the keys of work whose type port.inc says
(define (result! key t)
  (unless (memq key said-results)
    (let ([before (hashtable-ref results key #f)])
      (hashtable-set! results key (if (and before (not (string=? before t))) (either (append (alternatives before) (alternatives t))) t)))))
(define declared-fields '())   ; (fields (Deck (catalog "Track[]") ...) ...) of port.inc
;; A name port.inc gives what may be one record or another: (alias Entry "Part:Track|Group")
(define type-aliases '())
;; A type that is a package's own: (opaque (Prefs "moi_settings.Entry[]" "same_prefs")), how it is written and what says two are the same
(define opaque-types '())
;; Ways of writing that came with Sona, and are for an app whose port.inc has
;; (fields ...) or (hand ...): the ports before it are written as they were
(define sona-ways? #f)
(define said-params '())       ; (params (tagged "string" ...)) of port.inc: what a function takes, said outright
(define said-tags '())         ; the messages whose parts port.inc says
(define hand '())    ; the app's own words that port.inc says are written by hand: (name aether (types) result)
(define hand-file #f)
(define hand-lines '())
(define (word-of f)
  (cond [(and (pair? f) (eq? (car f) 'lib)) (or (assq (cadr f) words) (assq (cadr f) hand))]
        [(and (symbol? f) (assq f hand)) => values]
        [(and (symbol? f) (not (hashtable-ref kinds f #f))) (assq f prims)]
        [else #f]))
;; (find (fn [el] (eq? 'tasks (view/node-key el))) (view/nodes tree)): the
;; element on show that has that key
(define (element-search? x)
  (and (eq? (car x) 'find) (lib-head? (caddr x) 'nodes)
       (let ([b (caddr (cadr x))])
         (and (pair? b) (eq? (car b) 'eq?)
              (cond [(and (quoted? (cadr b)) (lib-head? (caddr b) 'node-key)) (cadr (cadr b))]
                    [(and (quoted? (caddr b)) (lib-head? (cadr b) 'node-key)) (cadr (caddr b))]
                    [else #f])))))
;; '((en (new . "New") ...) (fa ...)): what moi-i18n translates by
(define (catalog? d)
  (and (pair? d) (list? d)
       (for-all (lambda (row) (and (pair? row) (symbol? (car row)) (list? (cdr row)) (pair? (cdr row))
                                   (for-all (lambda (e) (and (pair? e) (symbol? (car e)) (string? (cdr e)))) (cdr row)))) d)))
;; (database/perform key root file (list migrate! ...) (fn [db report stopped?] ...)),
;; where the work asks nothing of report and stopped?
(define (db-work? x)
  (let ([ms (list-ref x 4)] [work (list-ref x 5)])
    (and (pair? ms) (eq? (car ms) 'list) (for-all symbol? (cdr ms))
         (pair? work) (eq? (car work) 'lambda) (= 3 (length (cadr work)))
         (not (exists (lambda (n) (memq n (free (caddr work)))) (cdr (cadr work)))))))
(define (bare t) (if (ends? t "?") (substring t 0 (- (string-length t) 1)) t))
;; What a guard's clauses are given: the condition, which is a package's
;; error or not, and what raises it again
;; What a guard gives when it has caught something
(define (handled x) (let ([handler (caddr x)]) (if (null? (cdr (cadr handler))) (caddr handler) (caddr (caddr handler)))))
(define (guard-locals x locals)
  (let ([ps (cadr (caddr x))])
    (if (null? (cdr ps)) locals   ; (guard (e [else ...]) ...): nothing asks what was raised
        (cons* (cons (car ps) "moi_csv.CsvError?") (cons (cadr ps) "raise") locals))))
;; An argument's type where the function it is given to never asks whether it
;; is there: what it is when it is
(define (given-type a param body locals)
  (let ([t (settled (type-of a locals))])
    (define (asked? x)
      (and (pair? x) (not (eq? (car x) 'quote))
           (or (and (memq (car x) '(if not or-else)) (eq? (cadr x) param))
               (and (not sona-ways?) (symbol? (car x)) (memq (hashtable-ref kinds (car x) #f) '(struct fn view)) (memq param (cdr x)) #t)   ; handed on as it is
               (exists asked? (if (list? x) x '())))))
    (if (and (ends? t "?") (or sona-ways? (symbol? a) (eq? (car a) 'field)) (not (asked? body))) (bare t) t)))
;; What a function has been given so far: a #f and nothing else is a bool
(define (types-given f) (let ([ts (hashtable-ref param-types f #f)]) (and ts (map (lambda (t) (if (string=? t "false") "bool" t)) ts))))
;; What a defevent gives: what the app says of it, or what the first of its
;; arms whose value can be told gives
(define (event-type f)
  (or (hashtable-ref types f #f)
      (let* ([names (hashtable-ref params-of f #f)]
             [around (map cons names (or (types-given f) (fail f " is never called: no types for what it takes")))])
        (or (exists (lambda (arm prepared) (try (lambda () (type-of (cdr prepared) (append (arm-locals arm) around)))))
                    (hashtable-ref arms-of f #f) (hashtable-ref bodies f #f))
            (fail "no type for what " f " gives")))))

;; (state/event-fn :amount): the tag of the message a control's change makes
(define (change-of x) (and (lib-call? x 'event-fn) (= 2 (length x)) (quoted? (cadr x)) (cadr (cadr x))))

;; The types the app's values leave unsaid, from how the app uses them: a
;; record's fields from the records it makes, a function's parameters from
;; its calls, a message's parts from where it is made, what work and
;; channels carry from what is done and sent.
;; A parameter that is a number here and some text there, (update-task t 'due
;; value): what it is given for one field says nothing of another. And what
;; each record's fields are before anything is told of them.
(define several '())
(define first-types '())
(define (note-several!)
  (let-values ([(fs all) (hashtable-entries param-types)])
    (vector-for-each (lambda (f ts) (for-each (lambda (p t) (when (union? t) (set! several (cons (cons f p) several)))) (hashtable-ref params-of f '()) ts)) fs all))
  (for-each (lambda (e) (for-each (lambda (field t) (when (and (string? (cdr field)) (width (bare (cdr field)))) (set-cdr! field t))) (car e) (cdr e))) first-types))
(define told '())    ; the functions whose types type-of has found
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
;; A function of the app's is given these: what it may be given is that, and
;; what it was given before. It is gone into once each time through, and
;; again when that is more than it was.
(define gone-into '())
(define changed? #f)
;; Whether a function takes what it is given as p for some text
(define (as-text? p body)
  (let look ([b body])
    (and (pair? b) (not (memq (car b) '(quote lib)))
         (or (and (memq (car b) '(string-length string-ref codes string=? string-foldcase string-upcase substring string->list)) (memq p (cdr b)) #t)
             (and (list? b) (exists look b))))))
;; A record's field that starts as #f and has not been told what else it holds
(define (unsettled? a locals)
  (and (pair? a) (eq? (car a) 'field)
       (let ([t (try (lambda () (type-of (cadr a) locals)))])
         (and t (struct-name? (bare t)) (eq? (cdr (or (assq (caddr a) (hashtable-ref structs (string->symbol (bare t)) '())) '(#f . #f))) 'maybe)))))
;; Whether a function takes what it is given as p for Scheme's data: hands it
;; to a word of moi's that takes any, or takes it apart
(define (as-datum? p body)
  (let look ([b body])
    (and (pair? b) (not (memq (car b) '(quote lib)))
         (or (and (memq (car b) '(vector-ref vector-copy vector?)) (eq? p (cadr b)))
             (and (pair? (car b)) (eq? (caar b) 'lib) (list? b)
                  (let ([w (assq (cadar b) words)])
                    (and w (caddr w) (= (length (caddr w)) (length (cdr b)))
                         (exists (lambda (a t) (and (eq? a p) (string=? t "Datum"))) (cdr b) (caddr w)))))
             (and (list? b) (exists look b))))))
(define (given! f ts go)
  (let* ([ts (cond [(assq f said-params) => cdr] [else ts])]
         [ts (let ([body (hashtable-ref bodies f #f)] [ps (hashtable-ref params-of f '())])
               (if (and (memq (hashtable-ref kinds f #f) '(fn view)) (= (length ps) (length ts)))
                   (map (lambda (p t) (if (and (string=? t "Datum") (as-text? p body)) "string" t)) ps ts)
                   ts))]
         [before (hashtable-ref param-types f #f)]
         [ts (if before (map join-types before ts) ts)]
         [ts (let ([body (hashtable-ref bodies f #f)] [ps (hashtable-ref params-of f '())])
               (if (and (memq (hashtable-ref kinds f #f) '(fn view)) (= (length ps) (length ts)))
                   (map (lambda (p t) (if (and (member t '("string" "int" "bool" "false")) (as-datum? p body)) "Datum" t)) ps ts)
                   ts))] [ts* (map (lambda (t) (if (string=? t "false") "bool" t)) ts)])
    (unless (and before (equal? before ts))
      (when (and debug? (member (symbol->string f) (list debug?))) (display (format "given ~a ~s (in ~a)\n" f ts at-work) (current-error-port)))
      (set! changed? #t)
      (for-each (lambda (f) (hashtable-delete! types f)) told) (set! told '())
      (hashtable-set! param-types f ts))
    (unless (and before (equal? before ts) (memq f gone-into))
      (set! gone-into (cons f gone-into))
      (let ([before at-work]) (set! at-work f) (go ts*) (set! at-work before)))))
;; What a function's parameters are, once all the calls have said
(define (settle-params!)
  (let-values ([(fs all) (hashtable-entries param-types)])
    (vector-for-each (lambda (f ts) (hashtable-set! param-types f (map (lambda (t) (if (string=? t "false") "bool" t)) ts))) fs all)))
;; The first time through, what one part does not tell yet is no matter to
;; the rest
(define (discover x locals)
  (if strict (discover-in x locals) (try (lambda () (discover-in x locals)))))
(define (discover-in x locals)
  (define (each xs) (for-each (lambda (a) (discover a locals)) xs))
  (when (pair? x)
    (let ([f (car x)])
      (cond
        [(eq? f 'quote)
         ;; '(tap) is a message that carries nothing; '(drag drag-end cancel), a list of words, says nothing of what drag does
         (when (and (pair? (cadr x)) (symbol? (car (cadr x))) (not (hashtable-ref tags (car (cadr x)) #f))) (hashtable-set! tags (car (cadr x)) '()))]
        [(memq f '(lib field)) (void)]
        ;; (case name [(search) ...]) asks whether it is one of some words, which are no message
        [(and (eq? f 'member) (= 3 (length x)) (pair? (caddr x)) (eq? (car (caddr x)) 'quote)) (discover (cadr x) locals)]
        [(loop? x)
         (each (map cadr (caddr x)))
         (discover (cadddr x) (loop-locals x locals))]
        ;; a painter is given the element it paints, and a command its send!
        [(eq? f 'lambda) (discover (caddr x) locals)]
        [(equal? f '(lib paint)) (discover (caddr (cadr x)) (cons* (cons (car (cadr (cadr x))) "tree") (cons (cadr (cadr (cadr x))) "int") locals)) (discover (caddr x) locals)]
        [(and (eq? f 'for-each) (lambda-of-one? (cadr x)))
         (discover (caddr x) locals)
         (discover (caddr (cadr x)) (cons (cons (car (cadr (cadr x))) (elem (type-of (caddr x) locals))) locals))]
        [(eq? f '$guard) (discover (handled x) (guard-locals x locals)) (discover (caddr (cadddr x)) locals)]
        [(and (eq? f 'equal?) (= 3 (length x)) (pair? (caddr x)) (eq? (car (caddr x)) 'list)) (discover (cadr x) locals)]
        ;; a form's fields are lists that start with a symbol, and are no messages
        [(equal? f '(lib forms/errors))
         (let fields ([x (cadr x)] [locals locals])
           (cond [(equal? x '(quote ())) (void)]
                 [(eq? (car x) 'let)
                  (for-each (lambda (b) (discover (cadr b) locals)) (cadr x))
                  (fields (caddr x) (append (map (lambda (b) (cons (car b) (type-of (cadr b) locals))) (cadr x)) locals))]
                 [else (for-each (lambda (a) (discover a locals)) (cddr (cadr x))) (fields (caddr x) locals)]))]
        ;; what is written as Scheme's data, and what a name of the app's comes to hold
        [(and (eq? f 'write) (pair? (cadr x)) (symbol? (car (cadr x))) (eq? (hashtable-ref kinds (car (cadr x)) #f) 'fn))
         (hashtable-set! types (car (cadr x)) "Datum") (discover (cadr x) locals)]
        [(and (eq? f 'set!) (eq? (hashtable-ref kinds (cadr x) #f) 'def))
         (discover (caddr x) locals)
         (unless (eq? (caddr x) #f)
           (let ([t (type-of (caddr x) locals)] [now (hashtable-ref types (cadr x) "bool")])
             (unless (memq (cadr x) said-types) (hashtable-set! types (cadr x) (if (and (string=? now "bool") (not (string=? t "bool"))) (join-types t "false") (join-types now t))))))]
        [(and (memq f '(map for-each)) (= 4 (length x)) (pair? (cadr x)) (eq? (car (cadr x)) 'lambda))
         (each (cddr x))
         (discover (caddr (cadr x)) (append (map (lambda (p xs) (cons p (elem (type-of xs locals)))) (cadr (cadr x)) (cddr x)) locals))]
        [(and (memq f '(find exists for-all)) (lambda-of-one? (cadr x)) (not (and (pair? (caddr x)) (eq? (car (caddr x)) 'string->list))) (not (and (eq? f 'find) (element-search? x))))
         (discover (caddr x) locals)
         (discover (caddr (cadr x)) (cons (cons (car (cadr (cadr x))) (elem (type-of (caddr x) locals))) locals))]
        [(eq? f 'list-sort)
         (discover (caddr x) locals)
         (let ([t (elem (type-of (caddr x) locals))]) (discover (caddr (cadr x)) (append (map (lambda (p) (cons p t)) (cadr (cadr x))) locals)))]
        [(equal? f '(lib gestures)) (discover (caddr (cadr x)) (cons (cons (car (cadr (cadr x))) "Msg") locals)) (discover (caddr x) locals)]
        ;; the wheel over a view: how far, and where
        [(and (equal? f '(lib on-wheel)) (= 3 (length x)))
         (when (made-function? (cadr x)) (discover (made-gives (cadr x) '(wheel-dy wheel-x wheel-y)) (append '((wheel-dy . "float") (wheel-x . "float") (wheel-y . "float")) locals)))
         (discover (caddr x) locals)]
        [(eq? f 'if) (discover (cadr x) locals) (discover (caddr x) (narrowed (cadr x) #t locals)) (discover (cadddr x) (narrowed (cadr x) #f locals))]
        ;; what is put in a table says what the table holds
        [(and (eq? f 'hashtable-set!) (symbol? (cadr x)) (table-type? (or (try (lambda () (type-of (cadr x) locals))) "")))
         (each (cddr x))
         (let ([t (if (eq? (cadddr x) #t) "bool" (type-of (cadddr x) locals))] [before (hashtable-ref table-types (cadr x) #f)])
           (unless (equal? before t)
             (when before (fail "a table that holds more than one kind of thing: " (cadr x)))
             (hashtable-set! table-types (cadr x) t) (set! changed? #t)))]
        ;; work that is told when to stop, whose key may be one of several
        [(and (equal? f '(lib perform)) (memv (length x) '(3 4 5)) (pair? (caddr x)) (eq? (car (caddr x)) 'lambda) (= 2 (length (cadr (caddr x))))
              (or (= 4 (length x)) (not (quoted? (cadr x))) (exists (lambda (n) (memq n (free (caddr (caddr x))))) (cadr (caddr x)))))
         (let* ([ps (cadr (caddr x))] [locals (cons* (cons (car ps) "report") (cons (cadr ps) "fn") locals)] [body (caddr (caddr x))])
           (discover (cadr x) locals)
           (discover body locals)
           (result! (cond [(quoted? (cadr x)) (cadr (cadr x))] [(and (pair? (cadr x)) (eq? (car (cadr x)) 'cons) (quoted? (cadr (cadr x)))) (cadr (cadr (cadr x)))] [else 'any]) (type-of body locals)))]
        ;; the message work sends when it is done carries what it gave
        [(and (equal? f '(lib perform)) (quoted? (cadr x)) (pair? (caddr x)) (eq? (car (caddr x)) 'lambda))
         (discover (caddr (caddr x)) locals)
         (result! (cadr (cadr x)) (type-of (caddr (caddr x)) locals))]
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
         (when (= (length x) 6) (discover (list-ref x 5) locals))
         ;; a row is given its item, and how wide it is where the rows are measured
         (let ([ps (cadr (list-ref x 4))])
           (discover (caddr (list-ref x 4)) (append (list (cons (car ps) (elem (type-of (caddr x) locals)))) (if (pair? (cdr ps)) (list (cons (cadr ps) "float")) '()) locals)))]
        ;; what moi/navigation's views hand the app: a visit to draw, a tab to name
        [(and (equal? f '(lib navui/host)) (= 5 (length x)) (lambda-of-one? (list-ref x 4)))
         (each (list-head (cdr x) 3))
         (discover (caddr (list-ref x 4)) (cons (cons (car (cadr (list-ref x 4))) "Visit") locals))]
        [(and (equal? f '(lib navui/tabs)) (= 4 (length x)) (lambda-of-one? (cadddr x)))
         (each (list-head (cdr x) 2))
         (discover (caddr (cadddr x)) (cons (cons (car (cadr (cadddr x))) "string") locals))]
        [(and (equal? f '(lib nav/restore)) (= 4 (length x)) (lambda-of-one? (cadddr x)))
         (each (list-head (cdr x) 2))
         (discover (caddr (cadddr x)) (cons (cons (car (cadr (cadddr x))) "Visit") locals))]
        ;; work on a database: the migrations, each given it, and then the work
        [(and (equal? f '(lib db/perform)) (= 6 (length x)) (db-work? x))
         (let* ([work (list-ref x 5)] [db (car (cadr work))] [locals (cons (cons db "Db") locals)])
           (each (list (cadr x) (caddr x) (cadddr x)))
           (for-each (lambda (m) (discover (list m db) locals)) (cdr (list-ref x 4)))
           (discover (caddr work) locals)
           (result! (if (quoted? (cadr x)) (cadr (cadr x)) 'any) (type-of (caddr work) locals)))]
        [(and (equal? f '(lib db/transaction)) (= 3 (length x)) (thunk? (caddr x)))
         (discover (cadr x) locals) (discover (caddr (caddr x)) locals)]
        [(eq? f 'let)
         (each (map cadr (cadr x)))
         (discover (caddr x) (append (asked-in (cadr x)) (map (lambda (b) (cons (car b) (binding-type b (caddr x) locals))) (cadr x)) locals))]
        [(and (memq f '(map filter remp)) (pair? (cadr x)) (eq? (car (cadr x)) 'lambda))
         (discover (caddr x) locals)
         (discover (caddr (cadr x)) (cons (cons (car (cadr (cadr x))) (elem (type-of (caddr x) locals))) locals))]
        [(and (eq? f 'list) (pair? (cdr x)) (pair? (cadr x)) (eq? (car (cadr x)) 'quote) (symbol? (cadr (cadr x))))
         (each (cddr x))
         (let ([before (hashtable-ref tags (cadr (cadr x)) #f)] [ts (map (lambda (a) (if (and sona-ways? (eq? a #f)) "false" (type-of a locals))) (cddr x))])
           (unless (memq (cadr (cadr x)) said-tags)
             (let ([now (if (and before (= (length before) (length ts)))
                            (map (lambda (a b) (cond [(and (width a) (width b)) (join-types a b)]
                                                     ;; a part that is moi's #f here and something there may not be there
                                                     [(and sona-ways? (or (string=? a "false") (string=? b "false") (ends? a "?") (ends? b "?"))) (join-types a b)]
                                                     [else b])) before ts)
                            ts)])
               ;; a part that is #f where one message is made and something where another is, may not be there
               (unless sona-ways?
                 (for-each (lambda (a i) (when (eq? a #f) (set! falsy-parts (cons (cons (cadr (cadr x)) i) falsy-parts)))) (cddr x) (iota (length (cddr x))))
                 (when (= (length now) (length ts))
                   (set! now (map (lambda (n b t i)
                                    (let ([other (find (lambda (c) (and c (not (string=? c "bool")))) (list n b t))])
                                      (if (and other (member (cons (cadr (cadr x)) i) falsy-parts)) (if (ends? other "?") other (string-append other "?")) n)))
                                  now (or (and before (= (length before) (length ts)) before) (map (lambda (t) #f) ts)) ts (iota (length ts))))))
               (unless (equal? now before) (when sona-ways? (set! changed? #t)))
               (hashtable-set! tags (cadr (cadr x)) now))))]
        [(and (symbol? f) (hashtable-ref structs f #f))
         => (lambda (fields)
              (each (cdr x))
              (for-each
                (lambda (field a)
                  (let ([t (try (lambda () (type-of a locals)))])
                    (cond [(or (not t) (string=? t "Datum") (and (symbol? a) (member (cons at-work a) several) #t) (string=? t "nil") (and (union? t) (cdr field))) (void)]
                          [(not (cdr field)) (set-cdr! field t)]
                          [(and (eq? (cdr field) 'maybe) (not (string=? t "bool")) (not (union? t))) (set-cdr! field (if (ends? t "?") t (string-append t "?")))]
                          [(and (eq? (cdr field) 'nil) (ends? t "[]")) (set-cdr! field t)]
                          [(and (string? (cdr field)) (width (bare (cdr field))) (width (bare t))) (set-cdr! field (join-types (cdr field) t))])))
                fields (cdr x)))]
        ;; what a slider's change carries is a value it can have
        [(and (equal? f '(lib slider)) (= 8 (length x)) (change-of (list-ref x 7)))
         => (lambda (tag)
              (each (list-head (cdr x) 6))
              (hashtable-set! tags tag (list (if (for-all (lambda (a) (string=? (type-of a locals) "int")) (list-head (list-tail x 3) 4)) "int" "float"))))]
        ;; what a date picker's change carries is (year month day), and a time picker's the minutes from midnight
        [(and (equal? f '(lib date-picker)) (memv (length x) '(5 6)) (change-of (list-ref x 4)))
         => (lambda (tag) (each (list-head (cdr x) 3)) (hashtable-set! tags tag (list "int[]")))]
        [(and (equal? f '(lib time-picker)) (= (length x) 5) (change-of (list-ref x 4)))
         => (lambda (tag) (each (list-head (cdr x) 3)) (hashtable-set! tags tag (list "int")))]
        [(and (equal? f '(lib event-fn)) (quoted? (cadr x)))
         (when (null? (hashtable-ref tags (cadr (cadr x)) '()))
           (hashtable-set! tags (cadr (cadr x)) (append (map (lambda (a) (type-of a locals)) (cddr x)) '("string"))))]
        [(and (symbol? f) (eq? (hashtable-ref kinds f #f) 'event))
         (each (cdr x))
         (given! f (map (lambda (a) (type-of a locals)) (cdr x)) (lambda (ts) (discover-arms f ts)))]
        [(and (symbol? f) (memq (hashtable-ref kinds f #f) '(fn view command)))
         (each (cdr x))
         (given! f (map (lambda (a p) (if (or (eq? a #f) (unsettled? a locals)) "false" (given-type a p (hashtable-ref bodies f #f) locals))) (cdr x) (hashtable-ref params-of f #f))
           (lambda (ts) (discover (hashtable-ref bodies f #f) (map cons (hashtable-ref params-of f #f) ts))))]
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
;; 1/30, which Scheme has exactly, is the nearest float
(define (float x) (cond [(and (number? x) (exact? x) (integer? x)) (string-append (number->string x) ".0")]
                        [(and (number? x) (exact? x)) (number->string (inexact x))]
                        [else (number->string x)]))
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
  (and (not (assq x locals)) (eq? (hashtable-ref kinds x #f) 'def) (let ([t (hashtable-ref types x #f)]) (and t (or (struct-type? t) (and (string=? (written t) "Part") #t))))))
(define (struct-type? t) (let ([n (string->symbol t)]) (or (hashtable-ref structs n #f) (assq n runtime-structs)) ))
;; A name whose value may be moi's #f: an Aether optional
(define (optional? x locals)
  (cond [(symbol? x)
         (let ([t (cond [(assq x locals) => cdr] [else (hashtable-ref types x #f)])])
           (and t (ends? t "?")))]
        [(and (pair? x) (eq? (car x) 'field)) (let ([t (try (lambda () (type-of x locals)))]) (and t (ends? t "?")))]
        [else #f]))
;; The optional's type, where a value may be nothing
(define (may-be-nothing x locals)
  (and (or (optional? x locals)
           (and (pair? x)
                (or (lib-head? x 'marquee) (and (eq? (car x) 'if) (eq? (cadddr x) #f)) (word-of (car x)) (memq (car x) '(find or-else))
                    (and (symbol? (car x)) (memq (hashtable-ref kinds (car x) #f) '(fn event def))))))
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
  (let* ([t (type-of x locals)] [several? (and (union? t) (pair? x) (eq? (car x) 'list))]
         [v (cond [(or several? (string=? t "long")) ""] [(optional? x locals) (raw x locals depth)] [else (value x locals depth)])])
    (cond [(eq? x #f) "no_part()"]
          [(and sona-ways? (or (quoted? x) (string=? t "symbol"))) (string-append "symbol_part(" v ")")]
          [(string=? t "Datum") v]
          [(string=? t "long") (string-append "float_part(" (value-as x "float" locals depth) ")")]
          [several? (string-append "list_part([" (join (map (lambda (a) (part a locals depth)) (cdr x)) ", ") "])")]
          [(union? t) v]
          [(member t '("string[][]" "string[][]?")) (string-append "rows_part(" v ")")]
          [(assoc t '(("int" . "int_part") ("float" . "float_part") ("long" . "float_part") ("int?" . "maybe_part") ("float[]?" . "floats_part") ("string" . "text_part") ("bool" . "bool_part") ("string[]" . "texts_part")))
           => (lambda (e) (string-append (cdr e) "(" v ")"))]
          [(as-part (if (and (ends? t "?") (or (symbol? x) (and (pair? x) (eq? (car x) 'field)))) (raw x locals depth) v) t) => values]
          [else (no x)])))
;; A record that work gives goes to the window's thread as a Part, and is made
;; a record again there: the records that do, for which the two are written
(define travelled '())
(define travel-more #f)   ; whether lists of them, or one that may not be there, travel too
(define (travels! t)
  (let ([name (string->symbol t)])
    (unless (memq name travelled)
      (set! travelled (cons name travelled))
      ;; and those in it
      (for-each (lambda (f) (when (struct-name? (bare (field-type (cdr f)))) (travels! (bare (field-type (cdr f)))))) (hashtable-ref structs name '())))))
(define (struct-name? t) (and (hashtable-ref structs (string->symbol t) #f) #t))
;; some text that is a value of type t, as a Part
(define (as-part text t)
  (cond [(and (ends? t "[]") (not (starts? t "Part:")) (or (tuple? t) (pair-type? (elem-of t)) (union? (elem-of t)))) (string-append "list_part(" text ")")]
        [(or (member t '("Datum" "Nav" "Visit")) (pair-type? t) (union? t) (tuple? t)) text]
        [(and (ends? t "[]") (struct-name? (elem-of t))) (travels! (elem-of t)) (set! travel-more #t) (string-append (string-downcase (elem-of t)) "s_part(" text ")")]
        [(and (ends? t "?") (struct-name? (bare t))) (travels! (bare t)) (set! travel-more #t) (string-append "maybe_" (string-downcase (bare t)) "_part(" text ")")]
        [(string=? t "float?") (string-append "maybe_float_part(" text ")")]
        [(string=? t "int[]") (string-append "ints_part(" text ")")]
        [(string=? t "int[]?") (string-append "maybe_ints_part(" text ")")]
        [(string=? t "string[]?") (string-append "maybe_texts_part(" text ")")]
        [(and (ends? t "[]?") (not (starts? t "Part:")) (let ([e (elem-of (bare t))]) (or (tuple? e) (pair-type? e) (union? e)))) (string-append "maybe_list_part(" text ")")]
        [(and (ends? t "?") (pair-type? (bare t))) (string-append "(" text " ?? no_part())")]
        [(string=? t "Datum?") (string-append "(" text " ?? no_part())")]
        [(assoc t '(("int" . "int_part") ("float" . "float_part") ("string" . "text_part") ("bool" . "bool_part") ("string[]" . "texts_part") ("int?" . "maybe_part")
                    ("string?" . "maybe_text_part") ("Datum[]" . "list_part") ("Msg" . "message_part") ("Msg?" . "maybe_message_part")))
         => (lambda (e) (string-append (cdr e) "(" text ")"))]
        [(struct-name? t) (travels! t) (string-append (string-downcase t) "_part(" text ")")]
        [else #f]))
(define (travel-lines!)
  (for-each
    (lambda (name)
      (let ([fields (hashtable-ref structs name #f)] [low (string-downcase (symbol->string name))])
        (line 0 "// A " name " that work gives, as the Part it comes to the window's thread as, and made again there")
        (line 0 low "_part(r: " name ") -> Part {")
        (line 1 "return list_part([" (join (map (lambda (f) (or (as-part (string-append "r." (snake (car f))) (field-type (cdr f))) (fail "a " name "'s " (car f) " can not go from work to the window"))) fields) ", ") "])")
        (line 0 "}")
        (line 0 low "_of(p: Part) -> " name " {")
        (line 1 "return " name " { "
              (join (map (lambda (f i) (string-append (snake (car f)) ": " (or (part-read (string-append "p.parts[" (number->string i) "]") (field-type (cdr f))) (fail "a " name "'s " (car f) " can not come from work")))) fields (iota (length fields))) ", ")
              " }")
        (line 0 "}")
        (when travel-more
        (line 0 low "s_part(rs: " name "[]) -> Part {")
        (line 1 "parts = make([]Part, 0)")
        (line 1 "for r in rs { parts.push(" low "_part(r)) }")
        (line 1 "return list_part(parts)")
        (line 0 "}")
        (line 0 low "s_of(p: Part) -> " name "[] {")
        (line 1 "rs = make([]" name ", 0)")
        (line 1 "for part in p.parts { rs.push(" low "_of(part)) }")
        (line 1 "return rs")
        (line 0 "}")
        (line 0 "maybe_" low "_part(r: " name "?) -> Part {")
        (line 1 "if r == none { return no_part() }")
        (line 1 "return " low "_part(r!)")
        (line 0 "}")
        (line 0 low "_or_none(p: Part) -> " name "? {")
        (line 1 "if !is_list(p) { return none }")
        (line 1 "return " low "_of(p)")
        (line 0 "}")) (newline out)))
    (reverse travelled)))
(define (part-read place t)
  (cond [(assoc t '(("int" . ".n") ("float" . ".f") ("string" . ".s") ("symbol" . ".s") ("bool" . ".n != 0"))) => (lambda (e) (string-append place (cdr e)))]
        [(string=? t "string[]") (string-append "texts_of(" place ")")]
        [(string=? t "long") (string-append place ".f as long")]
        [(string=? t "int?") (string-append "int_of(" place ")")]
        [(string=? t "float[]?") (string-append "floats_of(" place ")")]
        [(member t '("Datum" "Nav" "Visit")) place]
        [(string=? t "string?") (string-append "text_or_none(" place ")")]
        [(string=? t "Datum[]") (string-append place ".parts")]
        [(string=? t "Msg") (string-append "message_of(" place ")")]
        [(string=? t "Msg?") (string-append "message_or_none(" place ")")]
        [(and (struct-name? t) (not (assq (string->symbol t) runtime-structs))) (travels! t) (string-append (string-downcase t) "_of(" place ")")]
        [(string=? t "string[][]") (string-append "rows_of(" place ")")]
        [(or (union? t) (pair-type? t) (and (tuple? t) (not (ends? t "[]")))) place]
        [(and (ends? t "?") (pair-type? (bare t))) (string-append "part_or_none(" place ")")]
        [(and (ends? t "[]") (struct-name? (elem-of t)) (not (assq (string->symbol (elem-of t)) runtime-structs)))
         (travels! (elem-of t)) (set! travel-more #t) (string-append (string-downcase (elem-of t)) "s_of(" place ")")]
        [(and (ends? t "?") (struct-name? (bare t)) (not (assq (string->symbol (bare t)) runtime-structs)))
         (travels! (bare t)) (set! travel-more #t) (string-append (string-downcase (bare t)) "_or_none(" place ")")]
        [(string=? t "float?") (string-append "float_or_none(" place ")")]
        [(string=? t "int[]") (string-append "ints_of(" place ")")]
        [(string=? t "int[]?") (string-append "ints_or_none(" place ")")]
        [(string=? t "string[]?") (string-append "texts_or_none(" place ")")]
        [(and (ends? t "[]") (or (tuple? t) (pair-type? (elem-of t)) (union? (elem-of t)))) (string-append place ".parts")]
        [(and (ends? t "[]?") (not (starts? t "Part:")) (let ([e (elem-of (bare t))]) (or (tuple? e) (pair-type? e) (union? e)))) (string-append "parts_or_none(" place ")")]
        [else #f]))
(define (message tag parts locals depth)
  (let ([tag (str (symbol->string tag))])
    (cond [(null? parts) (string-append "msg(" tag ")")]
          [(and (null? (cdr parts)) (string=? (type-of (car parts) locals) "int")) (string-append "msg_n(" tag ", " (value (car parts) locals depth) ")")]
          [(and (null? (cdr parts)) (string=? (type-of (car parts) locals) "string") (not (and sona-ways? (quoted? (car parts))))) (string-append "msg_s(" tag ", " (value (car parts) locals depth) ")")]
          [else (string-append "msg_of(" tag ", [" (join (map (lambda (p) (part p locals depth)) parts) ", ") "])")])))
;; An optional as it is, not taken to be there
(define (raw x locals depth)
  (if (or (symbol? x) (not (eq? (car x) 'field))) (if (symbol? x) (var-name x locals) (value x locals depth))
      (let ([of (value (cadr x) locals depth)])
        (string-append of (if (and sona-ways? (not (symbol? (cadr x))) (not (ends? of "!")) (ends? (or (try (lambda () (type-of (cadr x) locals))) "") "?")) "!" "") "." (snake (caddr x))))))
;; A value where a type is wanted: #f where it may be nothing is none, an
;; optional goes as it is, '() is no elements
;; What is asked of a value that may be #f: (member #f '("a")) is #f
(define (if-there x locals text)
  (if (and (symbol? x) (optional? x locals)) (string-append "(" (var-name x locals) " != none && " text ")") text))
(define (value-as x t locals depth)
  (cond [(and (string=? t "float") (integer? x) (exact? x)) (float x)]
        ;; a record where what may be one or another goes, and back; and lists of them
        [(and (pair? type-aliases) (not (starts? t "Part:")) (not (eq? x #f)) (not (equal? x '(quote ())))
              (let ([u (try (lambda () (type-of x locals)))])
                (and u (not (string=? u t)) (not (string=? u "nil")) (not (string=? (bare u) (bare t)))
                     (let ([a (if (ends? t "[]") (and (ends? u "[]") (not (starts? u "Part:")) (elem-of t)) (bare t))]
                           [b (if (ends? t "[]") (and (ends? u "[]") (not (starts? u "Part:")) (elem-of u)) (bare u))])
                       (and a b (not (starts? t "Part:")) (or (and (struct-name? a) (union? b) (member a (alternatives b)))
                                    (and (struct-name? b) (assoc a type-aliases) (member b (alternatives a))))
                            u)))))
         => (lambda (u)
              (let ([text (if (and (ends? u "?") (optional? x locals)) (raw x locals depth) (value x locals depth))])
                (cond [(struct-name? (bare (if (ends? t "[]") (elem-of t) t))) (or (part-read (if (ends? u "[]") (string-append "list_part(" text ")") text) t) (no x))]
                      [(ends? t "[]") (string-append (as-part text u) ".parts")]
                      [else (as-part text u)])))]
        [(and (string=? t "Datum") (not (datum? x locals))) (written-datum x locals depth)]
        [(and sona-ways? (string=? t "Msg") (pair? x) (eq? (car x) 'list) (= 2 (length x)) (symbol? (cadr x))) (string-append "msg(" (value (cadr x) locals depth) ")")]
        [(and (string=? t "Msg") (or (eq? x #f) (and (pair? x) (eq? (car x) 'if)) (may-be-nothing x locals))) (some-message x locals depth)]
        [(and (width t) (datum? x locals)) (or (part-read (value x locals depth) t) (no x))]
        [(and (member (bare t) '("string" "bool" "int")) (datum? x locals)) (or (part-read (value x locals depth) t) (no x))]
        [(and sona-ways? (not (member t '("Datum" "Datum?"))) (not (union? t)) (datum? x locals) (part-read "" t)) (part-read (value x locals depth) t)]
        ;; a number where a fraction is wanted: what it is made of is made so
        [(and (string=? t "float") (pair? x) (eq? (car x) 'if) (= 4 (length x)) (member (type-of x locals) '("int" "long" "float")))
         (value x locals depth #f "float")]
        [(and (string=? t "float") (pair? x) (memq (car x) '(+ - *)) (string=? (type-of x locals) "int") (not (heavy? x)) (for-all (lambda (a) (or (number? a) (symbol? a) (and (pair? a) (eq? (car a) 'field)))) (cdr x)))
         (string-append "(" (value x locals depth) ") as float")]
        [(and (string=? t "float") (member (type-of x locals) '("int" "long")))
         (string-append (if (symbol? x) (value x locals depth) (string-append "(" (value x locals depth) ")")) " as float")]
        [(and (eq? x #f) (ends? t "?")) "none"]
        [(and (eq? x #f) (string=? t "string")) "\"\""]
        [(and (ends? t "?") (optional? x locals)) (raw x locals depth)]
        [(and sona-ways? (equal? x '(quote ())) (ends? t "[]") (not (starts? t "Part:"))) (string-append "make([]" (written (elem-of t)) ", 0)")]
        [(equal? x '(quote ())) "[]"]
        ;; the points of a path, written out
        [(and (pair? x) (eq? (car x) 'quote) (pair? (cadr x)) (string=? t "float[][]") (for-all (lambda (p) (and (list? p) (for-all number? p))) (cadr x)))
         ;; an array written out can not hold another: each point is a list of its own
         (let ([r (temp)])
           (line depth r " = make([]float[], 0)")
           (for-each (lambda (p) (line depth r ".push([" (join (map (lambda (n) (float n)) p) ", ") "])")) (cadr x))
           r)]
        [(and (pair? x) (eq? (car x) 'quote) (pair? (cadr x)) (ends? t "[]") (for-all number? (cadr x)))
         (string-append "[" (join (map (lambda (n) (value-as n (elem t) locals depth)) (cadr x)) ", ") "]")]
        [(union? t) (part x locals depth)]
        ;; what may be one thing or another, where it is known which
        [(union-of x locals) (or (and (string=? t "int?") (part-read (value x locals depth) t)) (part-read (value x locals depth) (bare t)) (no x))]
        ;; a list written out where a function takes one
        [(and (string=? t "string[]") (lib-args? x)) (string-append "[" (join (map (lambda (a) (value a locals depth)) (if (eq? (car x) 'quote) (cadr x) (cdr x))) ", ") "]")]
        [(and sona-ways? (not (ends? t "?")) (not (union? t)) (pair? x) (symbol? (car x)) (memq (hashtable-ref kinds (car x) #f) '(fn event))
              (ends? (or (try (lambda () (type-of x locals))) "") "?"))
         (let ([text (value x locals depth)]) (if (ends? text "!") text (string-append text "!")))]
        [else (value x locals depth #f (and (ends? t "?") t))]))
;; A message, or the one that says there is none
(define (some-message x locals depth)
  (cond [(eq? x #f) "no_msg()"]
        [(and (pair? x) (eq? (car x) 'if)) (string-append "if " (truth (cadr x) locals depth) " { " (some-message (caddr x) locals depth) " } else { " (some-message (cadddr x) locals depth) " }")]
        [(may-be-nothing x locals) (string-append (if (symbol? x) (raw x locals depth) (value x locals depth)) " ?? no_msg()")]
        [else (value x locals depth)]))
;; A record's fields that hold one of Scheme's symbols, by what they start as:
;; as a string here, but written to a file without quotes
(define symbolic '())
(define (symbolic? x locals)
  (or (quoted? x)
      (and (pair? x) (eq? (car x) 'field) (member (cons (string->symbol (bare (type-of (cadr x) locals))) (caddr x)) symbolic) #t)))
;; What is to be written as Scheme's data: a list of things that differ
(define (written-datum x locals depth)
  (cond [(symbolic? x locals) (string-append "symbol_part(" (value x locals depth) ")")]
        [(and (pair? x) (eq? (car x) 'list)) (string-append "list_part([" (join (map (lambda (a) (written-datum a locals depth)) (cdr x)) ", ") "])")]
        [(and (pair? x) (eq? (car x) 'map) (lambda-of-one? (cadr x)))
         (let* ([r (temp)] [name (car (cadr (cadr x)))] [xs (value (caddr x) locals depth)])
           (line depth r " = make([]Part, 0)")
           (line depth "for " (snake name) " in " xs " {")
           (line (+ depth 1) r ".push(" (written-datum (caddr (cadr x)) (cons (cons name (elem (type-of (caddr x) locals))) locals) (+ depth 1)) ")")
           (line depth "}")
           (string-append "list_part(" r ")"))]
        [else (part x locals depth)]))
(define (lib-args? x) (and (pair? x) (or (and (eq? (car x) 'quote) (pair? (cadr x)) (for-all string? (cadr x))) (and (eq? (car x) 'list) (pair? (cdr x)) (for-all string? (cdr x))))))
;; Whether x is some of Scheme's data, read from a file
(define (datum? x locals)
  (and (or (symbol? x)
           (and (pair? x) (or (memq (car x) '(car cadr cdr list-ref read vector-ref field msg-part vector-copy vector-of))
                              (and (symbol? (car x)) (memq (hashtable-ref kinds (car x) #f) '(fn def)) #t)
                              (and (pair? (car x)) (eq? (caar x) 'lib)))))
       (equal? (try (lambda () (type-of x locals))) "Datum")))
(define (union-of x locals) (let ([t (try (lambda () (type-of x locals)))]) (and t (union? t) t)))
;; A test: an optional is true when it is there
(define (truth x locals depth)
  (cond [(optional? x locals) (string-append (raw x locals depth) " != none")]
        [(and sona-ways? (symbol? x) (equal? (try (lambda () (type-of x locals))) "int")) (string-append (value x locals depth) " != 0")]
        [(and (symbol? x) (table-type? (or (try (lambda () (type-of x locals))) ""))) "true"]
        [(and (pair? x) (eq? (car x) 'not) (optional? (cadr x) locals)) (string-append (raw (cadr x) locals depth) " == none")]
        [(and (pair? x) (eq? (car x) 'if) (= 4 (length x)) (eq? (cadddr x) #f)) (both x locals depth)]
        [(or (and (symbol? x) (union-of x locals)) (datum? x locals)) (string-append "is_true(" (value x locals depth) ")")]
        [(and sona-ways? (pair? x) (symbol? (car x)) (memq (hashtable-ref kinds (car x) #f) '(fn event)) (union-of x locals)) (string-append "is_true(" (value x locals depth) ")")]
        [(and (pair? x) (eq? (car x) 'not) (datum? (cadr x) locals)) (string-append "!is_true(" (value (cadr x) locals depth) ")")]
        [(and sona-ways? (pair? x) (eq? (car x) 'not) (symbol? (cadr x)) (union-of (cadr x) locals)) (string-append "!is_true(" (value (cadr x) locals depth) ")")]
        [(and (pair? x) (eq? (car x) 'not) (pair? (cadr x)) (symbol? (car (cadr x))) (hashtable-ref kinds (car (cadr x)) #f) (may-be-nothing (cadr x) locals))
         (string-append (value (cadr x) locals depth) " == none")]
        [(and (pair? x) (eq? (car x) 'or-else) (or (may-be-nothing (cadr x) locals) (may-be-nothing (caddr x) locals)))
         (string-append (truth (cadr x) locals depth) " || " (truth (caddr x) locals depth))]
        [(and (pair? x) (symbol? (car x)) (hashtable-ref kinds (car x) #f) (may-be-nothing x locals)) (string-append (value x locals depth) " != none")]
        [(and (pair? x) (word-of (car x)) (may-be-nothing x locals)) (string-append (value x locals depth) " != none")]
        [else (value x locals depth)]))
;; (and a b), as a test
(define (both x locals depth)
  (define (side a) (side* a depth))
  (define (side* a depth)
    (let ([text (truth a locals depth)])
      (if (and (pair? a) (or (and (eq? (car a) 'or-else) (not (may-be-nothing (cadr a) locals))) (and (eq? (car a) 'member) (contains? text " || ")))) (string-append "(" text ")") text)))
  (let* ([a (side (cadr x))] [n temps] [b (capture (lambda () (set! temps (+ temps 1)) (side* (caddr x) (+ depth 1))))])
    (if (string=? (car b) "") (begin (set! temps n) (string-append a " && " (side (caddr x))))
        (let ([r (format "r~a" (+ n 1))])
          (line depth r " = false")
          (line depth "if " a " {")
          (display (car b) out)
          (unless (string=? (cdr b) r) (line (+ depth 1) r " = " (cdr b)))
          (line depth "}")
          r))))
;; An operand of an infix operator, in brackets where Aether would take it
;; apart otherwise: one that binds no tighter, on the right, or looser
(define (rank op) (case op [(* /) 3] [(+ - add1 sub1) 2] [(= < > <= >= eq? eqv? equal? string=?) 1] [(if or-else) 0] [else 4]))
(define (operand x op right? t locals depth)
  (let* ([text (value-as x t locals depth)]
         [mine (cond [(not (pair? x)) 4]
                     [(and (eq? (car x) 'or-else) (may-be-nothing (cadr x) locals)) 4]   ; in brackets already
                     [(symbol? (car x)) (rank (car x))] [else 4])])
    (if (or (ends? text " as float") (starts? text "if ") (< mine (rank op)) (and right? (= mine (rank op)) (not (memq op '(+ and))))
            (and right? (eq? op '+) (= mine 1)))
        (string-append "(" text ")") text)))
;; The records eq? is asked of
(define compared '())
(define (same-lines!)
  (for-each
    (lambda (name)
      (line 0 "// eq? of two, which here are values: one where every field is")
      (line 0 "same_" (string-downcase (symbol->string name)) "(a: " name ", b: " name ") -> bool {")
      (line 1 "return " (join (map (lambda (f) (let ([n (snake (car f))]) (if (ends? (field-type (cdr f)) "[]") (string-append "same_list(a." n " as ptr, a." n ".len, b." n " as ptr, b." n ".len)") (string-append "a." n " == b." n)))) (hashtable-ref structs name #f)) " && "))
      (line 0 "}") (newline out))
    compared))
;; Whether a is b, of things of type t; either may be an optional, said by maybe-a? and maybe-b?
(define (same-text t a b)
  (let ([name (string->symbol (bare t))])
    (cond [(hashtable-ref structs name #f)
           (unless (memq name compared) (set! compared (cons name compared)))
           (string-append "same_" (string-downcase (symbol->string name)) "(" a ", " b ")")]
          [else (string-append a " == " b)])))
;; A list to go through, which is there: one that may not be is taken to be
(define (there x locals depth)
  (let ([text (value x locals depth)])
    (if (and sona-ways? (not (ends? text "!")) (ends? (or (try (lambda () (type-of x locals))) "") "?")) (string-append text "!") text)))
;; x, to hold something of a list against: said once, and whether it is there
(define (held x locals depth k)
  (let* ([t (type-of x locals)] [maybe? (ends? t "?")]
         [text (if (and maybe? (optional? x locals)) (raw x locals depth) (value x locals depth))]
         [name (if (or (symbol? x) (string? x) (number? x)) text (let ([r (temp)]) (line depth r " = " text) r))])
    (k (if maybe? (string-append name "!") name) (if maybe? (string-append name " != none && ") ""))))
;; The names bound so far in the function being written, and their types. A
;; name has one type in the whole of an Aether function, wherever it is
;; bound, so one bound again as another type goes by another name.
(define bound '())
;; What is bound where a closure begins is the function's around it: to bind
;; it again in there would change the function's, so there it is another name
(define outside '())
(define-syntax in-closure (syntax-rules () [(_ e ...) (fluid-let ([outside bound] [bound bound]) e ...)]))
;; The words of moi_ui.ae's that the function being written calls: a local of
;; that name would hide the word, so it goes by another
(define avoid '())
(define (words-called x)
  (cond [(not (pair? x)) '()]
        [(memq (car x) '(quote lib)) '()]
        [(and (pair? (car x)) (eq? (caar x) 'lib) (member (builder (cadar x)) runtime-words))
         (cons (builder (cadar x)) (words-called (cdr x)))]
        [else (append (words-called (car x)) (words-called (cdr x)))]))
(define (own-name name t locals)
  (let ([before (assq name bound)] [word? (and (member (snake name) avoid) #t)])
    (cond [(and (not word?) (not before) (not (assq name locals))) (set! bound (cons (cons name t) bound)) name]
          [(and (not word?) before (string=? (cdr before) t) (not (assq name locals)) (not (assq name outside))) name]
          [else (let next ([i 2])
                  (let ([n (string->symbol (format "~a_~a" name i))])
                    (if (or (assq n locals) (assq n outside) (let ([before (assq n bound)]) (and before (not (string=? (cdr before) t))))) (next (+ i 1)) (own-name n t locals))))])))
;; A name for what a loop goes through, no other's that is in use
(define (unused-name name locals) (own-name name "" locals))
(define row-name #f)
;; A let's names, written, and its body, to be written after them
(define (bind x locals depth)
  (let loop ([bs (cadr x)] [locals locals] [body (caddr x)])
    (if (null? bs) (values locals body)
        (let* ([b (car bs)] [t0 (type-of (cadr b) locals)] [t (binding-type b body locals)] [n (own-name (car b) t locals)]
               [text (cond [(or (not (string=? t t0)) (and sona-ways? (equal? (cadr b) '(quote ())))) (value-as (cadr b) t locals depth)]
                           [(optional? (cadr b) locals) (raw (cadr b) locals depth)]
                           [else (value (cadr b) locals depth (snake n) (and (ends? t "?") t))])])
          (unless (string=? text (snake n))
            (if (and sona-ways? (string=? text "none") (ends? t "?"))
                (line depth "let " (snake n) ": " (written t) " = none")
                (line depth (snake n) " = " text)))
          (when (and (table-type? t) (not (string=? (table-holds t) "bool"))) (line depth (snake n) "_keys = make([]string, 0)"))
          (loop (cdr bs) (append (asked-in (list (list n (cadr b)))) (cons (cons n t) locals)) (if (eq? n (car b)) body (subst body (list (cons (car b) n)))))))))
;; Where what a body gives goes: #f to be returned, a name to be put in it, or
;; row for what a closure gives of a list's rows
(define giving #f)
;; A function written out for one of moi's words to call: its name here
(define (closure-of params ts body t locals depth)
  (let ([r (temp)])
    (line depth r " = |" (join (map (lambda (p pt) (string-append (snake p) ": " (written pt))) params ts) ", ") "| {")
    (in-closure (fluid-let ([giving #f]) (result (+ depth 1) body (append (map cons params ts) locals) t)))
    (line depth "}")
    r))
;; (title v), where title is the app's own word that port.inc says gives text:
;; what it takes that out of, with v in it
(define (taken-out x)
  (and (pair? x) (symbol? (car x)) (eq? (hashtable-ref kinds (car x) #f) 'fn)
       (let ([ps (hashtable-ref params-of (car x) '())] [body (hashtable-ref bodies (car x) #f)])
         (and (= (length ps) (length (cdr x))) (pair? body) (memq (car body) '(vector-ref car cadr list-ref))
              (subst body (map cons ps (cdr x)))))))
(define (lambda-of-one? x) (and (pair? x) (eq? (car x) 'lambda) (= 1 (length (cadr x)))))
;; Whether x does more than say a value
(define (steps? x) (and (pair? x) (not (memq (car x) '(quote lib lambda))) (or (memq (car x) '(begin let for-each $guard set!)) (exists steps? (if (list? x) x '()))) #t))
(define temps 0)
(define (temp) (set! temps (+ temps 1)) (format "r~a" temps))

;; An expression's Aether. What it needs said first (a list built by a
;; loop, a name bound) is written at depth, before the line the expression
;; goes in. into, when given, is the name a built list or a count is to
;; have.
(define value
  (case-lambda
    [(x locals depth) (value x locals depth #f)]
    [(x locals depth into) (value x locals depth into #f)]
    [(x locals depth into want)
     (define (v a) (value a locals depth))
     (define (lambda? a) (and (pair? a) (eq? (car a) 'lambda) (= 1 (length (cadr a)))))
     ;; for <the lambda's name> in <xs> { ... }: its body's value, and the locals in it
     (define (over fn xs k)
       (let* ([old (car (cadr fn))] [name (unused-name old locals)] [text (v xs)] [text (if (datum? xs locals) (string-append text ".parts") text)] [inner (cons (cons name (elem (type-of xs locals))) locals)])
         (k name text inner (if (eq? name old) (caddr fn) (subst (caddr fn) (list (cons old name)))))))
     ;; one of a list after another, until test says what it is; r starts as first
     (define (search fn xs first line-for)
       (let ([r (or into (temp))])
         (line depth (if (string=? first "none") (string-append "let " r ": " (written (type-of x locals))) r) " = " first)
         (over fn xs
           (lambda (name list inner body)
             (line depth "for " (snake name) " in " list " {")
             (line-for (+ depth 1) r (snake name) inner body)
             (line depth "}")))
         r))
     (cond
       [(string? x) (quoted-text x)]
       ;; what case gives when it is none of those: nothing, which is true
       [(equal? x '(void)) "true"]
       [(char? x) (number->string (char->integer x))]
       [(boolean? x) (if x "true" "false")]
       ;; a number of six figures in hex is a colour
       [(and (integer? x) (exact? x) (>= x #x100000)) (string-append "0x" (string-downcase (number->string x 16)))]
       [(and (number? x) (exact? x) (not (integer? x))) (float x)]
       [(number? x) (number->string x)]
       [(symbol? x)
        (cond
          [(and (eq? (hashtable-ref kinds x #f) 'computed) (not (assq x locals))) (string-append (snake x) "()")]
          ;; a value that may be #f is an optional: here it is taken to be there
          [(optional? x locals) (string-append (var-name x locals) "!")]
          [(record-var? x locals) (string-append (var-name x locals) "!")]
          [else (var-name x locals)])]
       [(not (pair? x)) (string-append "/* untranslated: " (str x) " */")]
       [(eq? (car x) 'typed) (value-as (caddr x) (cadr x) locals depth)]
       ;; a message, asked what it is and taken apart
       [(eq? (car x) 'msg-is)
        (let ([e (v (cadr x))] [n (cadddr x)])
          (string-append e ".tag == " (word (caddr x))
            (cond [(list-ref x 4) (string-append " && " e ".parts.len == " (number->string n))]
                  [(> n 0) (string-append " && " e ".parts.len >= " (number->string n))] [else ""])))]
       [(eq? (car x) 'msg-part)
        (let ([place (string-append (v (cadr x)) ".parts[" (number->string (cadddr x)) "]")])
          (or (part-read place (type-of x locals)) place))]
       ;; a vector of things that differ is Scheme's data; one copied; one asked after
       [(eq? (car x) 'vector-of)
        (if (string=? (type-of x locals) "Datum")
            (string-append "vector_part([" (join (map (lambda (a) (written-datum a locals depth)) (cdr x)) ", ") "])")
            (value (cons 'list (cdr x)) locals depth into))]
       [(and (eq? (car x) 'quote) (catalog? (cadr x)))
        (let ([r (or into (temp))])
          (line depth r " = make([]string, 0)")
          (for-each (lambda (row) (for-each (lambda (e) (line depth r ".push(" (str (symbol->string (car row))) ")  " r ".push(" (str (symbol->string (car e))) ")  " r ".push(" (quoted-text (cdr e)) ")")) (cdr row))) (cadr x))
          r)]
       [(and (eq? (car x) 'quote) (member (try (lambda () (type-of x locals))) '("Datum" "Datum[]")))
        (let literal ([d (cadr x)] [top? (string=? (type-of x locals) "Datum[]")])
          (cond [(and top? (pair? d)) (string-append "[" (join (map (lambda (e) (literal e #f)) d) ", ") "]")]
                [(vector? d) (string-append "vector_part([" (join (map (lambda (e) (literal e #f)) (vector->list d)) ", ") "])")]
                [(or (pair? d) (null? d)) (string-append "list_part([" (join (map (lambda (e) (literal e #f)) d) ", ") "])")]
                [(string? d) (string-append "text_part(" (quoted-text d) ")")]
                [(symbol? d) (string-append "symbol_part(" (str (symbol->string d)) ")")]
                [(boolean? d) (if d "bool_part(true)" "no_part()")]
                [(and (integer? d) (exact? d)) (string-append "int_part(" (number->string d) ")")]
                [(number? d) (string-append "float_part(" (float d) ")")]
                [else (no d)]))]
       ;; which of two records something is: they travel as lists of their fields, and no two here are as long
       [(asks-record (car x))
        => (lambda (name)
             (let ([t (type-of (cadr x) locals)])
               (cond [(string=? (bare t) (symbol->string name)) "true"]
                     [(union? t)
                      (let ([n (length (hashtable-ref structs name '()))])
                        (when (exists (lambda (a) (and (struct-name? a) (not (string=? a (symbol->string name))) (= n (length (hashtable-ref structs (string->symbol a) '()))))) (alternatives t))
                          (fail "two records of as many fields can not be told apart: " t))
                        (string-append (v (cadr x)) ".parts.len == " (number->string n)))]
                     [else "false"])))]
       [(and (eq? (car x) 'vector-copy) (member (type-of (cadr x) locals) '("string[]" "int[]" "float[]")))
        (string-append (cdr (assoc (type-of (cadr x) locals) '(("string[]" . "copy_texts") ("int[]" . "copy_ints") ("float[]" . "copy_floats")))) "(" (v (cadr x)) ")")]
       [(and (eq? (car x) 'memv) (char? (cadr x)) (pair? (caddr x)) (eq? (car (caddr x)) 'string->list))
        (string-append "has_char(" (value-as (cadr (caddr x)) "string" locals depth) ", " (number->string (char->integer (cadr x))) ")")]
       [(eq? (car x) 'vector-copy) (string-append "copy_part(" (v (cadr x)) ")")]
       [(eq? (car x) 'vector?) (string-append "is_vector(" (v (cadr x)) ")")]
       [(and (eq? (car x) 'vector-length) (datum? (cadr x) locals)) (string-append (v (cadr x)) ".parts.len")]
       [(eq? (car x) 'string-foldcase) (string-append "fold_case(" (value-as (cadr x) "string" locals depth) ")")]
       [(eq? (car x) 'string->symbol) (value-as (cadr x) "string" locals depth)]
       [(and (eq? (car x) 'for-all) (eq? (cadr x) 'char-numeric?) (pair? (caddr x)) (eq? (car (caddr x)) 'string->list))
        (string-append "all_digits(" (value-as (cadr (caddr x)) "string" locals depth) ")")]
       [(and (eq? (car x) 'read) (pair? (cadr x)) (eq? (car (cadr x)) 'open-input-string))
        (string-append "read_text_datum(" (value-as (cadr (cadr x)) "string" locals depth) ")")]
       [(and (eq? (car x) 'string?) (datum? (cadr x) locals)) (string-append "is_text(" (v (cadr x)) ")")]
       ;; (string? (title v)), of what the app's own word takes out of Scheme's data
       [(and (eq? (car x) 'string?) (taken-out (cadr x))) => (lambda (raw) (string-append "is_text(" (value raw locals depth) ")"))]
       [(and (eq? (car x) 'char-whitespace?) (symbol? (cadr x))) (string-append "is_space(" (v (cadr x)) ")")]
       ;; one of some texts, or of some characters
       [(and (eq? (car x) 'member) (= 3 (length x)) (pair? (caddr x)) (eq? (car (caddr x)) 'quote) (pair? (cadr (caddr x))) (for-all string? (cadr (caddr x))))
        (if-there (cadr x) locals (string-append "has_text([" (join (map quoted-text (cadr (caddr x))) ", ") "], " (value-as (cadr x) "string" locals depth) ")"))]
       [(and (eq? (car x) 'member) (= 3 (length x)) (pair? (caddr x)) (eq? (car (caddr x)) 'quote) (pair? (cadr (caddr x))) (for-all char? (cadr (caddr x))))
        (let ([a (v (cadr x))]) (join (map (lambda (c) (string-append a " == " (number->string (char->integer c)))) (cadr (caddr x))) " || "))]
       [(and (eq? (car x) 'member) (= 3 (length x)) (equal? (try (lambda () (type-of (caddr x) locals))) "string[]"))
        (if-there (cadr x) locals (string-append "has_text(" (v (caddr x)) ", " (value-as (cadr x) "string" locals depth) ")"))]
       ;; moi/navigation
       [(lib-head? x 'nav/start) (string-append "nav_start([" (join (map v (cdr x)) ", ") "])")]
       [(and (lib-head? x 'nav/restore) (= 4 (length x)) (lambda-of-one? (cadddr x)))
        (let* ([f (cadddr x)] [a (v (cadr x))] [b (value-as (caddr x) "Datum" locals depth)]
               [r (closure-of (cadr f) '("Visit") (caddr f) "bool" locals depth)])
          (string-append "nav_restore(" a ", " b ", " r ")"))]
       [(and (memq (car x) '(eq? eqv? equal?)) (= 3 (length x)) (member (try (lambda () (type-of (cadr x) locals))) '("Nav" "Visit")))
        (string-append "same_nav(" (v (cadr x)) ", " (v (caddr x)) ")")]
       ;; equal, of Scheme's data and whatever it is held to
       [(and (memq (car x) '(eq? eqv? equal?)) (= 3 (length x)) (not (quoted? (cadr x))) (not (quoted? (caddr x)))
             (let ([t (try (lambda () (type-of (cadr x) locals)))] [u (try (lambda () (type-of (caddr x) locals)))])
               (and t u (or (member t '("Datum" "Datum?")) (member u '("Datum" "Datum?"))))))
        (string-append "same_part(" (part (cadr x) locals depth) ", " (part (caddr x) locals depth) ")")]
       [(and (lib-head? x 'i18n/orient) (= 3 (length x))) (string-append "moi_i18n.orient(" (v (cadr x)) ", " (v (caddr x)) ")")]
       ;; moi/database
       [(or (lib-head? x 'db/query) (lib-head? x 'db/execute!))
        (string-append "moi_database." (if (lib-head? x 'db/query) "query" "execute") "(" (v (cadr x)) ", " (v (caddr x)) ", ["
                       (join (map (lambda (a) (part a locals depth)) (cdddr x)) ", ") "])")]
       [(and (symbol? (car x)) (null? (cdr x)) (assq (car x) locals))
        => (lambda (e)
             (cond [(string=? (cdr e) "fn") (string-append "holds(" (snake (car x)) ")")]
                   [(string=? (cdr e) "moi_csv.Reader") (string-append "moi_csv.row(&" (snake (car x)) ")")]
                   [else (no x)]))]
       [(equal? x '(lib dt/utc)) "moi_datetime.utc()"]
       ;; one of moi's own themes, by its name
       [(and (eq? (car x) 'lib) (memq (cadr x) '(night day high-contrast))) (if (eq? (cadr x) 'high-contrast) "\"contrast\"" (str (symbol->string (cadr x))))]
       [(and (lib-head? x 'inset) (= 3 (length x))) (string-append "inset_box(" (v (cadr x)) ", " (value-as (caddr x) "float" locals depth) ")")]
       [(and (lib-head? x 'inset) (= 6 (length x))) (string-append "inset_sides(" (v (cadr x)) ", " (join (map (lambda (a) (value-as a "float" locals depth)) (cddr x)) ", ") ")")]
       ;; a dialog for more than one file
       [(and (lib-head? x 'documents/open!) (= 3 (length x)) (eq? (caddr x) #t)) (string-append "open_documents(" (value-as (cadr x) "string[]" locals depth) ")")]
       ;; the second of a message: what it carries first
       [(and (eq? (car x) 'cadr) (equal? (try (lambda () (bare (type-of (cadr x) locals)))) "Msg")) (string-append "first_text(" (v (cadr x)) ")")]
       ;; a loop that gives something on its way to a value
       [(loop? x)
        (let* ([r (or into (temp))] [t (type-of x locals)])
          (line depth "let " r ": " (written t) " = " (zero t))
          (fluid-let ([giving r]) (loop-lines depth x locals t))
          (if (and (ends? t "?") (not want)) (string-append r "!") r))]
       ;; (or a b), of what may be Scheme's #f
       [(and (eq? (car x) 'or-else) (let ([t (union-of (cadr x) locals)]) (and t (member "false" (alternatives t)) (not (may-be-nothing (cadr x) locals)))))
        (let ([r (or into (temp))])
          (line depth r " = " (v (cadr x)))
          (line depth "if !is_true(" r ") {")
          (let ([b (value-as (caddr x) (type-of (cadr x) locals) locals (+ depth 1))]) (line (+ depth 1) r " = " b))
          (line depth "}")
          r)]
       ;; (cons dx dy), and its car and cdr
       [(and (eq? (car x) 'cons) (equal? (try (lambda () (type-of x locals))) "Pair"))
        (string-append "Pair { a: " (value-as (cadr x) "float" locals depth) ", b: " (value-as (caddr x) "float" locals depth) " }")]
       [(and (memq (car x) '(car cdr)) (= 2 (length x)) (equal? (try (lambda () (type-of (cadr x) locals))) "FieldError"))
        (string-append (v (cadr x)) (if (eq? (car x) 'car) ".key" ".text"))]
       [(and (eq? (car x) 'cdr) (= 2 (length x)) (pair? (cadr x)) (eq? (car (cadr x)) 'assq) (= 3 (length (cadr x)))
             (equal? (try (lambda () (type-of (caddr (cadr x)) locals))) "FieldError[]"))
        (string-append "option_label(" (v (caddr (cadr x))) ", " (value-as (cadr (cadr x)) "string" locals depth) ")")]
       [(and (memq (car x) '(car cdr)) (equal? (try (lambda () (bare (type-of (cadr x) locals)))) "Pair"))
        (string-append (v (cadr x)) (if (eq? (car x) 'car) ".a" ".b"))]
       [(and (eq? (car x) 'cons) (pair-type? (or (try (lambda () (type-of x locals))) "")))
        (string-append "pair_part(" (part (cadr x) locals depth) ", " (part (caddr x) locals depth) ")")]
       [(and (memq (car x) '(car cdr)) (pair-type? (or (try (lambda () (bare (type-of (cadr x) locals)))) "")))
        (let ([place (string-append (v (cadr x)) ".parts[" (if (eq? (car x) 'car) "0" "1") "]")]) (or (part-read place (type-of x locals)) (no x)))]
       [(and (memq (car x) '(car cadr)) (let ([t (or (try (lambda () (settled (type-of (cadr x) locals)))) "")]) (and (union? t) (not (tuple-of t)) (member "Msg" (alternatives t)))))
        (string-append "message_of(" (v (cadr x)) ")" (if (eq? (car x) 'car) ".tag" ".parts[0]"))]
       [(and (memq (car x) '(car cadr list-ref)) (or (not (eq? (car x) 'list-ref)) (integer? (caddr x))) (tuple-of (or (try (lambda () (type-of (cadr x) locals))) "")))
        (let ([place (string-append (v (cadr x)) ".parts[" (case (car x) [(car) "0"] [(cadr) "1"] [else (number->string (caddr x))]) "]")]) (or (part-read place (type-of x locals)) (no x)))]
       ;; two lists of numbers, either of which may not be there
       [(and (eq? (car x) 'equal?) (= 3 (length x)) (equal? (try (lambda () (type-of (cadr x) locals))) "float[]?"))
        (let ([side (lambda (a) (if (optional? a locals) (raw a locals depth) (v a)))])
          (string-append "same_floats(" (side (cadr x)) ", " (side (caddr x)) ")"))]
       [(and (lib-head? x 'csv/csv-error?) (symbol? (cadr x))) (string-append (snake (cadr x)) " != none")]
       [(and (lib-head? x 'csv/row-number) (symbol? (cadr x))) (string-append (snake (cadr x)) "!.row")]
       [(and (lib-head? x 'csv/column-number) (symbol? (cadr x))) (string-append (snake (cadr x)) "!.column")]
       [(and (word-of (car x)) (or (not (caddr (word-of (car x)))) (= (length (cdr x)) (length (caddr (word-of (car x)))))))
        (let* ([w (word-of (car x))] [ts (caddr w)])
          (if (not ts) (cadr w)
              (string-append (cadr w) "(" (join (filter values (map (lambda (a t) (and (not (string=? t "tree")) (value-as a t locals depth))) (cdr x) ts)) ", ") ")")))]
       [(equal? x '(time-second (current-time))) "current_seconds()"]
       [(memq (car x) '(time-second date->time-utc)) (v (cadr x))]     ; an instant is its seconds
       [(eq? (car x) 'make-time) (v (cadddr x))]
       [(assq (car x) '((date-year . "year") (date-month . "month") (date-day . "day") (date-week-day . "week_day")))
        => (lambda (e) (string-append (v (cadr x)) "." (cdr e)))]
       [(element-search? x) => (lambda (key) (string-append "element_keyed(" (str (symbol->string key)) ")"))]
       ;; Scheme's data, read from a file: what it is, and its parts
       [(eq? (car x) 'read) (string-append "read_datum(&" (snake (cadr x)) ")")]
       [(and (memq (car x) '(list? boolean? string? fixnum? eof-object?)) (datum? (cadr x) locals))
        (string-append (cdr (assq (car x) '((list? . "is_list") (boolean? . "is_bool") (string? . "is_text") (fixnum? . "is_int") (eof-object? . "is_end")))) "(" (v (cadr x)) ")")]
       [(and (memq (car x) '(car cadr list-ref vector-ref)) (datum? (cadr x) locals))
        (string-append (v (cadr x)) ".parts[" (case (car x) [(car) "0"] [(cadr) "1"] [else (v (caddr x))]) "]")]
       [(and (eq? (car x) 'length) (datum? (cadr x) locals)) (string-append (v (cadr x)) ".parts.len")]
       [(and (eq? (car x) 'string-length) (datum? (cadr x) locals)) (string-append "char_count(" (v (cadr x)) ".s)")]
       [(and (eq? (car x) 'eq?) (quoted? (cadr x)) (datum? (caddr x) locals)) (string-append "is_symbol(" (v (caddr x)) ", " (v (cadr x)) ")")]
       [(and (eq? (car x) 'member) (datum? (cadr x) locals) (eq? (car (caddr x)) 'quote) (for-all symbol? (cadr (caddr x))))
        (join (map (lambda (s) (string-append "is_symbol(" (v (cadr x)) ", " (str (symbol->string s)) ")")) (cadr (caddr x))) " || ")]
       [(equal? x '(make-eqv-hashtable)) "make([]int, 0)"]
       [(eq? (car x) 'make-table) (string-append "make([]" (let ([t (table-holds (type-of x locals))]) (if (string=? t "bool") "string" (written t))) ", 0)")]
       [(and (eq? (car x) 'hashtable-contains?) (table-type? (type-of (cadr x) locals)))
        (string-append "has_text(" (table-keys (cadr x) locals) ", " (value-as (caddr x) "string" locals depth) ")")]
       [(and (eq? (car x) 'hashtable-ref) (table-type? (type-of (cadr x) locals)))
        (let ([r (or into (temp))] [i (temp)])
          (line depth "let " r ": " (written (type-of x locals)) " = none")
          (line depth i " = text_index(" (table-keys (cadr x) locals) ", " (value-as (caddr x) "string" locals depth) ")")
          (line depth "if " i " >= 0 { " r " = " (snake (cadr x)) "[" i "] }")
          r)]
       [(eq? (car x) 'hashtable-contains?) (string-append "has_int(" (v (cadr x)) ", " (value-as (caddr x) "int" locals depth) ")")]
       ;; a rule of a form's, asked of some text
       [(and (symbol? (car x)) (eq? (hashtable-ref kinds (car x) #f) 'def) (equal? (hashtable-ref types (car x) #f) "moi_forms.Rule"))
        (string-append "moi_forms.check(" (v (car x)) ", " (v (cadr x)) ")")]
       [(and (lib-head? x 'sound/load) (string? (cadr x))) (string-append "moi_sound.load(" (str (cadr x)) ", sound_asset(" (str (cadr x)) "))")]
       [(lib-head? x 'forms/satisfies)
        (string-append "moi_forms.satisfies(|" (snake (if (made? (car (cadr (cadr x)))) 'value (car (cadr (cadr x))))) ": string| { return "
                       (truth (caddr (cadr x)) (cons (cons (car (cadr (cadr x))) "string") locals) depth) " }, " (v (caddr x)) ")")]
       [(lib-head? x 'forms/errors)
        (string-append "moi_forms.errors(["
          (join (let fields ([x (cadr x)])
                  (cond [(equal? x '(quote ())) '()]
                        [(eq? (car x) 'let) (let-values ([(inner body) (bind x locals depth)]) (set! locals inner) (fields body))]
                        [else (let ([f (cdr (cadr x))])
                                (let ([text (string-append "moi_forms.field(" (v (car f)) ", " (v (cadr f)) ", [" (join (map v (cddr f)) ", ") "])")])
                                  (cons text (fields (caddr x)))))])) ", ") "])")]
       [(eq? (car x) 'cdar) (string-append (v (cadr x)) "[0].text")]
       [(eq? (car x) 'message-of) (string-append "msg(" (v (cadr x)) ")")]
       [(and (eq? (car x) 'car) (pair? (cadr x)) (eq? (car (cadr x)) 'last-pair)) (let ([xs (v (cadr (cadr x)))]) (string-append xs "[" xs ".len - 1]"))]
       [(eq? (car x) 'vector-ref)
        (if (symbol? (cadr x)) (string-append (v (cadr x)) "[" (v (caddr x)) "]")
            (let ([r (temp)]) (line depth r " = " (v (cadr x))) (string-append r "[" (v (caddr x)) "]")))]
       [(and (eq? (car x) 'quote) (or (vector? (cadr x)) (and (pair? (cadr x)) (or (for-all number? (cadr x)) (for-all string? (cadr x))))))
        (let ([t (type-of x locals)])
          (string-append "[" (join (map (lambda (n) (value-as n (elem t) locals depth)) (if (vector? (cadr x)) (vector->list (cadr x)) (cadr x))) ", ") "]"))]
       [(eq? (car x) 'string->list) (string-append "chars(" (v (cadr x)) ")")]
       [(eq? (car x) 'string-ref) (string-append "char_code(" (v (cadr x)) ", " (v (caddr x)) ")")]
       [(and (memq (car x) '(char=? char<=?)) (for-all (lambda (a) (or (char? a) (string=? (type-of a locals) "char"))) (cdr x)))
        (let ([op (if (eq? (car x) 'char=?) " == " " <= ")])
          (let pairs ([as (map v (cdr x))]) (if (null? (cddr as)) (string-append (car as) op (cadr as)) (string-append (car as) op (cadr as) " && " (pairs (cdr as))))))]
       [(and (eq? (car x) 'find) (lambda? (cadr x)))
        (search (cadr x) (caddr x) "none"
          (lambda (depth r name inner body) (line depth "if " r " == none && " (truth body inner depth) " { " r " = " name " }")))]
       [(and (memq (car x) '(exists for-all)) (lambda? (cadr x)))
        (let ([any? (eq? (car x) 'exists)])
          (search (cadr x) (caddr x) (if any? "false" "true")
            (lambda (depth r name inner body)
              (if any? (line depth "if " (truth body inner depth) " { " r " = true }")
                  ;; the first that fails ends it, as his does
                  (begin (line depth "if " r " {") (let ([t (truth body inner (+ depth 1))]) (line (+ depth 1) r " = " t)) (line depth "}"))))))]
       ;; put in order, those that are alike left in the order they were
       [(and (eq? (car x) 'list-sort) (= 2 (length (cadr (cadr x)))))
        (let* ([r (or into (temp))] [e (temp)] [i (temp)] [xs (v (caddr x))] [t (elem (type-of x locals))] [ps (cadr (cadr x))]
               [inner (append (map (lambda (p) (cons p t)) ps) locals)] [d (+ depth 1)])
          (line depth r " = make([]" (written t) ", 0)")
          (line depth "for " e " in " xs " {")
          (line d i " = " r ".len")
          (line d r ".push(" e ")")
          (line d "while " i " > 0 {")
          (line (+ d 1) (snake (car ps)) " = " e)
          (line (+ d 1) (snake (cadr ps)) " = " r "[" i " - 1]")
          (let ([t (truth (caddr (cadr x)) inner (+ d 1))]) (line (+ d 1) "if !(" t ") { break }"))
          (line (+ d 1) r "[" i "] = " r "[" i " - 1]")
          (line (+ d 1) i " = " i " - 1")
          (line d "}")
          (line d r "[" i "] = " e)
          (line depth "}")
          r)]
       [(memq (car x) '(list-tail list-head))
        (let ([xs (if (symbol? (cadr x)) (v (cadr x)) (let ([r (temp)]) (line depth r " = " (v (cadr x))) r))] [n (v (caddr x))])
          (if (eq? (car x) 'list-tail) (string-append xs "[" n "..]") (string-append xs "[.." n "]")))]
       ;; a list without what is x
       [(memq (car x) '(remq remove))
        (let* ([r (or into (temp))] [e (temp)] [t (elem (type-of x locals))] [xs (there (caddr x) locals depth)])
          (held (cadr x) locals depth
            (lambda (a there)
              (line depth r " = make([]" (written t) ", 0)")
              (line depth "for " e " in " xs " { if !(" there (same-text t e a) ") { " r ".push(" e ") } }")))
          r)]
       [(eq? (car x) 'substq)
        (let* ([r (or into (temp))] [e (temp)] [t (elem (type-of x locals))] [new (value-as (cadr x) t locals depth)] [xs (v (cadddr x))])
          (held (caddr x) locals depth
            (lambda (a there)
              (line depth r " = make([]" (written t) ", 0)")
              (line depth "for " e " in " xs " { if " there (same-text t e a) " { " r ".push(" new ") } else { " r ".push(" e ") } }")))
          r)]
       [(eq? (car x) 'index-of)
        (let* ([r (or into (temp))] [i (temp)] [t (elem (type-of (caddr x) locals))] [xs (if (symbol? (caddr x)) (v (caddr x)) (let ([q (temp)]) (line depth q " = " (v (caddr x))) q))])
          (held (cadr x) locals depth
            (lambda (a there)
              (line depth r " = " xs ".len")
              (line depth "for " i " in 0.." xs ".len { if " r " == " xs ".len && " there (same-text t (string-append xs "[" i "]") a) " { " r " = " i " } }")))
          r)]
       [(eq? (car x) 'assoc)
        (let* ([r (or into (temp))] [e (temp)] [key (value-as (cadr x) "string" locals depth)] [xs (v (caddr x))])
          (line depth "let " r ": Part? = none")
          (line depth "for " e " in " xs " { if " r " == none && " e ".parts[0].s == " key " { " r " = " e " } }")
          r)]
       [(eq? (car x) 'random) (string-append "chance(" (v (cadr x)) ")")]
       [(eq? (car x) 'string-downcase) (string-append "lower_case(" (value-as (cadr x) "string" locals depth) ")")]
       [(memq (car x) '(string-ci=? string-ci<? string<?))
        (let ([a (value-as (cadr x) "string" locals depth)] [b (value-as (caddr x) "string" locals depth)])
          (case (car x) [(string-ci=?) (string-append "fold_case(" a ") == fold_case(" b ")")]
                        [(string-ci<?) (string-append "text_before(fold_case(" a "), fold_case(" b "))")]
                        [else (string-append "text_before(" a ", " b ")")]))]
       [(eq? (car x) 'real?) (string-append "is_number(" (v (cadr x)) ")")]
       [(eq? (car x) 'file-regular?) (string-append "is_file(" (v (cadr x)) ")")]
       [(and (eq? (car x) 'round) (= 2 (length x))) (string-append "fround(" (value-as (cadr x) "float" locals depth) ")")]
       ;; (fold-right f first xs): f of each of xs from the last, and what the ones after it came to
       [(and (eq? (car x) 'fold-right) (= 4 (length x)) (pair? (cadr x)) (eq? (car (cadr x)) 'lambda) (= 2 (length (cadr (cadr x)))))
        (let* ([r (or into (temp))] [i (temp)] [t (type-of x locals)] [xs (if (symbol? (cadddr x)) (v (cadddr x)) (let ([q (temp)]) (line depth q " = " (v (cadddr x))) q))]
               [ps (cadr (cadr x))] [e (elem (type-of (cadddr x) locals))]
               [p (own-name (car ps) e locals)] [acc (own-name (cadr ps) t locals)]
               [inner (cons* (cons p e) (cons acc t) locals)] [body (subst (caddr (cadr x)) (list (cons (car ps) p) (cons (cadr ps) acc)))])
          (line depth (snake acc) " = " (value-as (caddr x) t locals depth))
          (line depth "for " i " in 0.." xs ".len {")
          (line (+ depth 1) (snake p) " = " xs "[" xs ".len - 1 - " i "]")
          (let ([next (value-as body t inner (+ depth 1))]) (line (+ depth 1) (snake acc) " = " next))
          (line depth "}")
          (snake acc))]
       [(and (eq? (car x) 'append) (> (length x) 3))
        (let ([r (or into (temp))] [i (temp)] [t (type-of x locals)])
          (line depth r " = make([]" (written (elem t)) ", 0)")
          (for-each (lambda (a) (unless (equal? a '(quote ())) (let ([text (value-as a t locals depth)]) (line depth "for " i " in " text " { " r ".push(" i ") }")))) (cdr x))
          r)]
       [(and (eq? (car x) 'append) (= 3 (length x)))
        (let ([r (or into (temp))] [i (temp)] [a (v (cadr x))] [b (v (caddr x))])
          (line depth r " = make([]" (written (elem (type-of x locals))) ", 0)")
          (line depth "for " i " in " a " { " r ".push(" i ") }")
          (line depth "for " i " in " b " { " r ".push(" i ") }")
          r)]
       ;; two lists gone along together, as far as the first goes
       [(and (eq? (car x) 'map) (= 4 (length x)) (pair? (cadr x)) (eq? (car (cadr x)) 'lambda) (= 2 (length (cadr (cadr x)))))
        (let* ([each (lambda (e) (let ([text (v e)]) (if (symbol? e) text (let ([r (temp)]) (line depth r " = " text) r))))]
               [xs (each (caddr x))] [ys (each (cadddr x))] [i (temp)] [ps (cadr (cadr x))] [r (or into (temp))]
               [ts (list (elem (type-of (caddr x) locals)) (elem (type-of (cadddr x) locals)))]
               [names (map (lambda (p t) (own-name p t locals)) ps ts)] [inner (append (map cons names ts) locals)])
          (line depth r " = make([]" (written (elem (type-of x locals))) ", 0)")
          (line depth "for " i " in 0.." xs ".len {")
          (line (+ depth 1) (snake (car names)) " = " xs "[" i "]")
          (line (+ depth 1) (snake (cadr names)) " = " ys "[" i "]")
          (line (+ depth 1) r ".push(" (value-as (subst (caddr (cadr x)) (map cons ps names)) (elem (type-of x locals)) inner (+ depth 1)) ")")
          (line depth "}")
          r)]
       [(and (memq (car x) '(exact)) (pair? (cadr x)) (memq (car (cadr x)) '(round ceiling floor)))
        (string-append (cdr (assq (car (cadr x)) '((round . "iround") (ceiling . "iceil") (floor . "ifloor")))) "(" (value-as (cadr (cadr x)) "float" locals depth) ")")]
       [(memq (car x) '(floor ceiling)) (string-append (if (eq? (car x) 'floor) "ifloor" "iceil") "(" (value-as (cadr x) "float" locals depth) ")")]
       [(eq? (car x) 'abs) (string-append (if (string=? (type-of x locals) "float") "fmagnitude(" "imagnitude(") (v (cadr x)) ")")]
       [(eq? (car x) 'ash) (string-append "ash(" (v (cadr x)) ", " (v (caddr x)) ")")]
       [(and (eq? (car x) 'bitwise-and) (= 3 (length x))) (string-append "(" (v (cadr x)) " & " (v (caddr x)) ")")]
       [(and (eq? (car x) '-) (= 2 (length x)))
        (if (number? (cadr x)) (string-append "-" (v (cadr x))) (string-append "-" (operand (cadr x) '/ #t (type-of (cadr x) locals) locals depth)))]
       [(and (eq? (car x) 'div) (= 3 (length x))) (string-append (if (string=? (type-of x locals) "long") "ldiv(" "idiv(") (v (cadr x)) ", " (v (caddr x)) ")")]
       ;; the curve a place or a value goes by
       [(lib-head? x 'tween) (string-append "tween(" (join (cons (value-as (cadr x) "float" locals depth) (map v (cddr x))) ", ") ")")]
       [(and (lib-head? x 'spring) (= 3 (length x))) (string-append "spring(" (join (map (lambda (a) (value-as a "float" locals depth)) (cdr x)) ", ") ")")]
       ;; (theme/derive base (list 'color 'text c) ...): a theme made of another
       [(lib-head? x 'derive)
        (let ([r (or into (temp))])
          (line depth r " = derived_theme(" (theme-named (cadr x) locals depth) ")")
          (for-each
            (lambda (change)
              (let* ([c (cdr change)] [t (if (eq? (cadr (car c)) 'motion) "Curve" (type-of (caddr c) locals))] [group (cadr (car c))])
                (cond [(eq? group 'motion) (void)]   ; nothing here moves
                      [(eq? group 'color) (line depth "theme_color(" r ", " (word (cadr c)) ", " (v (caddr c)) ")")]
                      [(eq? group 'font) (line depth "theme_font(" r ", " (v (caddr c)) ")")]
                      [else (line depth "theme_size(" r ", " (word (car c)) ", " (word (cadr c)) ", " (value-as (caddr c) "float" locals depth) ")")])))
            (cddr x))
          r)]
       [(eq? (car x) 'open-bytevector-input-port) (v (cadr x))]
       ;; text and bytes being put together: std.strbuilder's, which what is
       ;; taken out of it ends
       [(memq (car x) '(open-output-string open-bytes)) "strbuilder.new(0)"]
       [(eq? (car x) 'get-output-string) (string-append "strbuilder.finish(" (v (cadr x)) ")")]
       [(eq? (car x) 'take-bytes) (string-append "strbuilder.finish_with_length(" (v (cadr x)) ")")]
       [(eq? (car x) 'codes) (string-append "chars(" (v (cadr x)) ")")]
       [(eq? (car x) 'code-at) (string-append (v (cadr x)) "[" (v (caddr x)) "]")]
       [(and (eq? (car x) 'char-whitespace?) (pair? (cadr x)) (memq (car (cadr x)) '(code-at string-ref)))
        (string-append "is_space(" (if (eq? (car (cadr x)) 'code-at) (v (cadr x)) (v (list 'char->integer (cadr x)))) ")")]
       [(and (eq? (car x) 'char->integer) (pair? (cadr x)) (eq? (car (cadr x)) 'code-at)) (v (cadr x))]
       [(and (memq (car x) '(string? symbol?)) (union-of (cadr x) locals)) (string-append "is_text(" (v (cadr x)) ")")]
       [(and (eq? (car x) 'pair?) (union-of (cadr x) locals)) (string-append "is_filled(" (v (cadr x)) ")")]
       [(and (eq? (car x) 'eof-object?) (optional? (cadr x) locals)) (string-append (raw (cadr x) locals depth) " == none")]
       ;; what a dialog came to: a list of documents, or a word
       [(and (memq (car x) '(car pair? eq?)) (symbol? (cadr x)) (string=? (type-of (cadr x) locals) "Selection?"))
        (let ([s (snake (cadr x))])
          (case (car x)
            [(car) (string-append s "!.docs[0]")]
            [(pair?) (string-append s " != none && " s "!.docs.len > 0")]
            [else (string-append s "?.what == " (v (caddr x)))]))]
       [(and (eq? (car x) 'pair?) (equal? (try (lambda () (bare (type-of (cadr x) locals)))) "Msg")) "true"]
       [(and (eq? (car x) 'pair?) (datum? (cadr x) locals)) (string-append "is_filled(" (v (cadr x)) ")")]
       [(and (eq? (car x) 'cdr) (datum? (cadr x) locals)) (string-append "rest_part(" (v (cadr x)) ")")]
       [(and (eq? (car x) 'cdr) (tuple-of (or (try (lambda () (type-of (cadr x) locals))) "")))
        (let ([t (type-of x locals)] [rest (string-append "rest_part(" (v (cadr x)) ")")]) (if (string=? t "Datum") rest (or (part-read rest t) (no x))))]
       [(and (eq? (car x) 'cdr) (union-of (cadr x) locals)) (string-append "rest_part(" (v (cadr x)) ")")]
       [(and (memq (car x) '(car cadr)) (let ([t (union-of (cadr x) locals)]) (and t (not (tuple-of t)) (find (lambda (a) (ends? a "[]")) (alternatives t)))))
        => (lambda (l) (or (part-read (string-append (v (cadr x)) ".parts[" (if (eq? (car x) 'car) "0" "1") "]") (elem-of l)) (no x)))]
       [(eq? (car x) 'pair?) (string-append (v (cadr x)) ".len > 0")]
       [(and (eq? (car x) 'null?) (union-of (cadr x) locals)) (string-append (v (cadr x)) ".parts.len == 0")]
       [(eq? (car x) 'null?) (string-append (v (cadr x)) ".len == 0")]
       [(memq (car x) '(positive? negative?)) (string-append (operand (cadr x) '> #f (type-of (cadr x) locals) locals depth) (if (eq? (car x) 'positive?) " > 0" " < 0"))]
       ;; something done on the way to a value
       [(eq? (car x) 'begin)
        (let loop ([xs (cdr x)]) (if (null? (cdr xs)) (value (car xs) locals depth into want) (begin (effect depth (car xs) locals) (loop (cdr xs)))))]
       [(and (memq (car x) '(car cadr)) (not (string=? (bare (type-of (cadr x) locals)) "Msg"))) (string-append (v (cadr x)) (if (eq? (car x) 'car) "[0]" "[1]"))]
       [(eq? (car x) 'cdr) (string-append (v (cadr x)) "[1..]")]
       [(eq? (car x) 'cons)
        (let ([r (or into (temp))] [i (temp)])
          (line depth r " = make([]" (written (elem (type-of x locals))) ", 0)")
          (line depth r ".push(" (v (cadr x)) ")")
          (line depth "for " i " in " (v (caddr x)) " { " r ".push(" i ") }")
          r)]
       ;; a function of no arguments, for something to call
       [(thunk? x)
        (let* ([r (or into (temp))] [body (caddr x)] [t (type-of body locals)])
          (line depth r " = || {")
          ;; a closure gives what its first return does, so one that may give
          ;; nothing gives a name of its own, which is of the type
          (fluid-let ([giving (and (ends? t "?") 'row)] [row-name (temp)])
            (if (and giving (not (string=? t "string[]?"))) (untranslated (+ depth 1) body)
                (begin (when giving (line (+ depth 1) "let " row-name ": " t " = none"))
                       (result (+ depth 1) body locals t))))
          (line depth "}")
          r)]
       [(and (eq? (car x) 'if) (= 4 (length x)) (or (union-of x locals) (and (catches? x) (equal? (try (lambda () (type-of x locals))) "Datum") "Datum")))
        => (lambda (t)
             (let ([r (or into (temp))])
               (line depth "let " r ": Part = no_part()")
               (fluid-let ([giving r]) (result depth x locals t))
               r))]
       [(and (eq? (car x) 'quote) (symbol? (cadr x))) (str (symbol->string (cadr x)))]
       ;; a message: '(reverse-order), (list :toggle id)
       [(and (eq? (car x) 'quote) (pair? (cadr x)) (symbol? (car (cadr x))) (null? (cdr (cadr x))))
        (string-append "msg(" (str (symbol->string (car (cadr x)))) ")")]
       [(and (eq? (car x) 'list) (pair? (cdr x)) (pair? (cadr x)) (eq? (car (cadr x)) 'quote) (symbol? (cadr (cadr x))))
        (message (cadr (cadr x)) (cddr x) locals depth)]
       [(and (eq? (car x) 'field) (let ([t (bare (type-of (cadr x) locals))]) (and (union? t) (record-with t (caddr x)))))
        => (lambda (name) (value `(field (typed ,(symbol->string name) ,(cadr x)) ,(caddr x)) locals depth))]
       [(eq? (car x) 'field)
        (let* ([of (v (cadr x))]
               [there (if (and sona-ways? (not (symbol? (cadr x))) (not (ends? of "!")) (ends? (or (try (lambda () (type-of (cadr x) locals))) "") "?")) "!" "")])
          (string-append of there "." (snake (caddr x)) (if (optional? x locals) "!" "")))]
       [(and (symbol? (car x)) (hashtable-ref structs (car x) #f))
        => (lambda (fields)
             (string-append (symbol->string (car x)) " { "
               (join (map (lambda (field a)
                            (let ([text (value-as a (field-type (cdr field)) locals depth)])
                              ;; a list the function made is the record's to keep, and the function's still: a view of it
                              (string-append (snake (car field)) ": " text
                                (if (and sona-ways? (symbol? a) (assq a locals) (ends? (field-type (cdr field)) "[]") (string=? text (snake a))) "[..]" ""))))
                          fields (cdr x)) ", ") " }"))]
       ;; what a form says is wrong: '((name . "Enter your name"))
       [(and (eq? (car x) 'quote) (pair? (cadr x)) (pair? (car (cadr x))))
        (let ([r (or into (temp))])
          (line depth r " = make([]FieldError, 0)")
          (for-each (lambda (e) (line depth r ".push(FieldError { key: " (str (symbol->string (car e))) ", text: " (str (cdr e)) " })")) (cadr x))
          r)]
       [(equal? x '(quote ())) "[]"]
       [(and sona-ways? (eq? (car x) 'or-else) (member (or (try (lambda () (type-of (cadr x) locals))) "") '("string" "int" "float"))) (v (cadr x))]
       [(eq? (car x) 'or-else)
        (if (may-be-nothing (cadr x) locals)
            (let* ([t (may-be-nothing (cadr x) locals)] [t (substring t 0 (- (string-length t) 1))]
                   [a (if (optional? (cadr x) locals) (raw (cadr x) locals depth) (v (cadr x)))])
              (if (and sona-ways? (optional? (caddr x) locals))
                  ;; either may not be there: the first that is, or neither
                  (let ([r (or into (temp))])
                    (line depth "let " r ": " (written (string-append t "?")) " = " a)
                    (line depth "if " r " == none { " r " = " (raw (caddr x) locals depth) " }")
                    (if want r (string-append r "!")))
                  (string-append "(" a " ?? " (value-as (caddr x) t locals depth) ")")))
            (let* ([a (truth (cadr x) locals depth)] [n temps] [b (capture (lambda () (set! temps (+ temps 1)) (truth (caddr x) locals (+ depth 1))))])
              (if (string=? (car b) "") (begin (set! temps n) (string-append a " || " (truth (caddr x) locals depth)))
                  (let ([r (format "r~a" (+ n 1))])
                    (line depth r " = true")
                    (line depth "if !(" a ") {")
                    (display (car b) out)
                    (unless (string=? (cdr b) r) (line (+ depth 1) r " = " (cdr b)))
                    (line depth "}")
                    r))))]
       [(and (eq? (car x) 'for-all) (eq? (cadr x) 'char-whitespace?) (pair? (caddr x)) (eq? (car (caddr x)) 'string->list))
        (string-append "blank(" (v (cadr (caddr x))) ")")]
       [(and (eq? (car x) 'string=?) (= 3 (length x))) (string-append (value-as (cadr x) "string" locals depth) " == " (value-as (caddr x) "string" locals depth))]
       ;; (and a b), where b may be nothing: an optional
       [(and (eq? (car x) 'if) (= 4 (length x)) (eq? (cadddr x) #f) (may-be-nothing (caddr x) locals))
        => (lambda (t)
             (let* ([r (or into (temp))] [test (truth (cadr x) locals depth)] [b (capture (lambda () (raw (caddr x) locals (+ depth 1))))])
               (line depth "let " r ": " (written t) " = none")
               (line depth "if " test " {")
               (display (car b) out) (line (+ depth 1) r " = " (cdr b))
               (line depth "}")
               r))]
       [(and (eq? (car x) 'if) (= 4 (length x)) (eq? (cadddr x) #f) (ends? (or (try (lambda () (type-of x locals))) "") "?"))
        (let ([r (or into (temp))] [t (type-of x locals)])
          (line depth "let " r ": " (written t) " = none")
          (line depth "if " (truth (cadr x) locals depth) " {")
          (let ([b (value (caddr x) locals (+ depth 1))]) (line (+ depth 1) r " = " b))
          (line depth "}")
          r)]
       [(and (eq? (car x) 'if) (= 4 (length x)) (eq? (cadddr x) #f)) (both x locals depth)]
       [(and (memq (car x) '(zero? odd? even?)) (= 2 (length x)))
        (let ([a (operand (cadr x) (if (eq? (car x) 'zero?) '= '*) #f (type-of (cadr x) locals) locals depth)])
          (case (car x) [(zero?) (string-append a " == 0")] [(odd?) (string-append a " % 2 != 0")] [else (string-append a " % 2 == 0")]))]
       [(and (memq (car x) '(mod modulo)) (= 3 (length x))) (string-append "imod(" (v (cadr x)) ", " (v (caddr x)) ")")]
       ;; the one of a list that is so far along it
       [(and (eq? (car x) 'list-ref) (= 3 (length x)) (let ([t (try (lambda () (type-of (cadr x) locals)))]) (and t (ends? (bare t) "[]") (not (starts? t "Part:")))))
        ;; a record's field that is a list is a place like a name: m.day[0]
        (string-append (if (or (symbol? (cadr x)) (and (not sona-ways?) (eq? (car (cadr x)) 'field) (symbol? (cadr (cadr x))) (not (optional? (cadr x) locals))))
                           (v (cadr x)) (let ([r (temp)]) (line depth r " = " (v (cadr x))) r)) "[" (v (caddr x)) "]")]
       ;; what case asks: is it one of these
       [(and (eq? (car x) 'member) (pair? (caddr x)) (eq? (car (caddr x)) 'quote) (for-all symbol? (cadr (caddr x))))
        (let ([a (if (optional? (cadr x) locals) (raw (cadr x) locals depth) (v (cadr x)))])
          (join (map (lambda (s) (string-append a " == " (str (symbol->string s)))) (cadr (caddr x))) " || "))]
       [(and (eq? (car x) 'member) (pair? (caddr x)) (eq? (car (caddr x)) 'quote) (for-all number? (cadr (caddr x))))
        (let ([a (operand (cadr x) '= #f "int" locals depth)]) (join (map (lambda (n) (string-append a " == " (number->string n))) (cadr (caddr x))) " || "))]
       [(and (eq? (car x) 'member) (lib-head? (caddr x) 'list)) (no x)]
       [(eq? (car x) 'string-length) (string-append "char_count(" (value-as (cadr x) "string" locals depth) ")")]
       [(and (eq? (car x) 'char->integer) (pair? (cadr x)) (eq? (car (cadr x)) 'string-ref))
        (string-append "char_code(" (v (cadr (cadr x))) ", " (v (caddr (cadr x))) ")")]
       ;; std.string's to_upper knows A to Z only, so it is asked for nothing else
       [(and (eq? (car x) 'string-upcase) (pair? (cadr x)) (eq? (car (cadr x)) 'format) (string? (cadr (cadr x)))
             (for-all (lambda (c) (char<? c #\x80)) (string->list (cadr (cadr x))))
             (for-all (lambda (a) (string=? (type-of a locals) "int")) (cddr (cadr x))))
        (string-append "string_to_upper(" (v (cadr x)) ")")]
       [(eq? (car x) 'string-upcase) (string-append "upper_case(" (value-as (cadr x) "string" locals depth) ")")]
       ;; what is displayed is put on the end of a string
       [(and (eq? (car x) 'with-output-to-string) (thunk? (cadr x)))
        (let ([r (or into (temp))])
          (line depth r " = \"\"")
          (fluid-let ([sink r]) (effect depth (caddr (cadr x)) locals))
          r)]
       [(and (eq? (car x) 'car) (string=? (bare (type-of (cadr x) locals)) "Msg")) (string-append (v (cadr x)) ".tag")]
       [(eq? (car x) 'let)
        (let-values ([(locals body) (bind x locals depth)]) (value body locals depth into))]
       [(and (eq? (car x) 'format) (string? (cadr x)))
        (let loop ([cs (string->list (cadr x))] [args (cddr x)] [acc '()])
          (cond
            [(null? cs) (string-append "\"" (apply string-append (reverse acc)) "\"")]
            [(and (char=? (car cs) #\~) (pair? (cdr cs)) (memv (cadr cs) '(#\a #\s #\d)) (pair? args))
             (loop (cddr cs) (cdr args) (cons (string-append "${" (let ([t (or (try (lambda () (type-of (car args) locals))) "")])
                                                                      (cond [(and (char=? (cadr cs) #\s) (string=? t "Msg")) (string-append "message_text(" (v (car args)) ")")]
                                                                            [(or (union? t) (string=? t "Datum") (pair-type? t) (tuple? t)) (string-append (if (char=? (cadr cs) #\s) "datum_text(" "shown(") (v (car args)) ")")]
                                                                            [(and (char=? (cadr cs) #\s) (string=? t "string")) (string-append "datum_text(text_part(" (v (car args)) "))")]
                                                                            [else (v (car args))])) "}") acc))]
            ;; ~,2f: a number with so many places after its point
            [(and (char=? (car cs) #\~) (> (length cs) 3) (char=? (cadr cs) #\,) (char-numeric? (caddr cs)) (char=? (cadddr cs) #\f) (pair? args))
             (loop (list-tail cs 4) (cdr args) (cons (string-append "${fixed_places(" (value-as (car args) "float" locals depth) ", " (string (caddr cs)) ")}") acc))]
            ;; ~2,'0d: a number so many wide, with noughts before
            [(and (char=? (car cs) #\~) (> (length cs) 5) (char-numeric? (cadr cs)) (equal? (list-head (cddr cs) 4) '(#\, #\' #\0 #\d)) (pair? args))
             (loop (list-tail cs 6) (cdr args) (cons (string-append "${padded(" (v (car args)) ", " (string (cadr cs)) ")}") acc))]
            ;; ~4,'0x: in hex, four wide, with noughts before
            [(and (char=? (car cs) #\~) (> (length cs) 5) (char-numeric? (cadr cs)) (equal? (list-head (cddr cs) 4) '(#\, #\' #\0 #\x)) (pair? args))
             (loop (list-tail cs 6) (cdr args) (cons (string-append "${hex(" (v (car args)) ", " (string (cadr cs)) ")}") acc))]
            [else (loop (cdr cs) args (cons (escaped (string (car cs))) acc))]))]
       [(and (eq? (car x) 'number->string) (= 2 (length x))) (string-append "\"${" (v (cadr x)) "}\"")]
       [(eq? (car x) 'string-append)
        (string-append "\"" (apply string-append (map (lambda (a) (if (string? a) (escaped a) (string-append "${" (v a) "}"))) (cdr x))) "\"")]
       ;; (< 0 v 1)
       [(and (memq (car x) '(< <= > >= =)) (= 4 (length x)))
        (let ([mid (if (heavy? (caddr x)) (let ([r (temp)]) (line depth r " = " (v (caddr x))) (string->symbol r)) (caddr x))])
          (let ([locals (if (eq? mid (caddr x)) locals (cons (cons mid (type-of (caddr x) locals)) locals))])
            (string-append (value (list (car x) (cadr x) mid) locals depth) " && " (value (list (car x) mid (cadddr x)) locals depth))))]
       [(and (assq (car x) infix) (or (= 3 (length x)) (and (memq (car x) '(+ - *)) (> (length x) 3))))
        (let ([t (let ([ts (map (lambda (a) (type-of a locals)) (cdr x))])
                   (cond [(member "float" ts) "float"] [(and (member "long" ts) (exists (lambda (a) (datum? a locals)) (cdr x))) "long"] [else "int"]))])
          (join (cons (operand (cadr x) (car x) #f t locals depth) (map (lambda (a) (operand a (car x) #t t locals depth)) (cddr x)))
                (string-append " " (cdr (assq (car x) infix)) " ")))]
       [(and (eq? (car x) '/) (= 3 (length x)))
        (string-append (operand (cadr x) '/ #f "float" locals depth) " / " (operand (caddr x) '/ #t "float" locals depth))]
       [(and (equal? (car x) '(lib clamp)) (= 4 (length x)) (string=? (type-of x locals) "float"))
        (string-append "fclamp(" (join (map (lambda (a) (value-as a "float" locals depth)) (cdr x)) ", ") ")")]
       ;; a gradient is a colour of its own: from one colour to another, or by stops '((0 #xffffff .64) ...),
       ;; down, across or round a point
       [(and (or (lib-head? x 'linear-gradient) (lib-head? x 'radial-gradient)) (pair? (cdr x)))
        (let* ([round? (lib-head? x 'radial-gradient)]
               [first (if round? (string-append (join (map (lambda (a) (value-as a "float" locals depth)) (list-head (cdr x) 3)) ", ")) (word (cadr x)))]
               [rest (if round? (cddddr x) (cddr x))]
               [stops (if (and (= 1 (length rest)) (pair? (car rest)) (eq? (car (car rest)) 'quote))
                          (cadr (car rest))
                          (list (list 0 (car rest) 1) (list 1 (cadr rest) 1)))]
               [each (lambda (pick as) (string-append "[" (join (map (lambda (stop) (let ([a (pick stop)]) (if (number? a) (if (eq? as 'colour) (colour a locals depth) (float a)) (value a locals depth)))) stops) ", ") "]"))])
          (if (and (not round?) (not (and (= 1 (length rest)) (pair? (car rest)) (eq? (car (car rest)) 'quote))))
              (string-append "linear_gradient2(" first ", " (value (car rest) locals depth) ", " (value (cadr rest) locals depth) ")")
              (string-append (if round? "radial_gradient(" "linear_gradient(") first ", " (each car 'float) ", " (each cadr 'colour) ", "
                             (each (lambda (stop) (if (pair? (cddr stop)) (caddr stop) 1)) 'float) ")")))]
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
       [(and (memq (car x) '(max min)) (>= (length x) 3))
        (let* ([t (type-of x locals)] [word (string-append (if (string=? t "float") "f" "i") (symbol->string (car x)) "(")])
          (fold-left (lambda (a b) (string-append word a ", " (value-as b t locals depth) ")")) (value-as (cadr x) t locals depth) (cddr x)))]
       [(side? x) (string-append (v (cadr x)) "." (symbol->string (cadr (car x))))]
       [(and (equal? (car x) '(lib insets)) (quoted? (cadr x))) (string-append "insets(" (word (cadr x)) ")")]
       [(and (equal? (car x) '(lib keep-awake!)) (quoted? (cadr x))) (string-append "keep_awake(" (word (cadr x)) ", " (v (caddr x)) ")")]
       ;; two records are one where every field is; two lists, where they are
       ;; one in memory, as eq? asks: a list made again is another
       [(and (memq (car x) '(eq? eqv? equal?)) (= 3 (length x))
             (let ([t (try (lambda () (type-of (cadr x) locals)))] [u (try (lambda () (type-of (caddr x) locals)))])
               (and t u (or (and (hashtable-ref structs (string->symbol (bare t)) #f) (list 'record t u)) (and (ends? t "[]") (ends? u "[]") (eq? (car x) 'eq?) (list 'list t u))
                            (and (string=? t "Msg") (string=? u "Msg") (list 'message t u))))))
        => (lambda (what)
             (case (car what)
               [(list) (let ([a (v (cadr x))] [b (v (caddr x))]) (string-append "same_list(" a " as ptr, " a ".len, " b " as ptr, " b ".len)"))]
               [(message) (string-append "same_message(" (v (cadr x)) ", " (v (caddr x)) ")")]
               [else
                (let* ([name (string->symbol (bare (cadr what)))]
                       ;; a call that may give nothing is asked once
                       [once (lambda (a t) (if (and (ends? t "?") (not (optional? a locals))) (let ([r (temp)]) (line depth r " = " (v a)) (string->symbol r)) a))]
                       [a (once (cadr x) (cadr what))] [b (once (caddr x) (caddr what))]
                       [locals (append (if (eq? a (cadr x)) '() (list (cons a (cadr what)))) (if (eq? b (caddr x)) '() (list (cons b (caddr what)))) locals)]
                       [say (lambda (a) (value a locals depth))])
                  (unless (memq name compared) (set! compared (cons name compared)))
                  (string-append (if (ends? (cadr what) "?") (string-append (raw a locals depth) " != none && ") "") (if (ends? (caddr what) "?") (string-append (raw b locals depth) " != none && ") "")
                    "same_" (string-downcase (symbol->string name)) "(" (say a) ", " (say b) ")"))]))]
       ;; of what may be one thing or another: a word it may be, or another such
       [(and sona-ways? (memq (car x) '(eqv? eq? equal?)) (= 3 (length x)) (or (union-of (cadr x) locals) (union-of (caddr x) locals)))
        (let ([a (cadr x)] [b (caddr x)])
          (cond [(quoted? b) (string-append "is_word(" (v a) ", " (word b) ")")]
                [(quoted? a) (string-append "is_word(" (v b) ", " (word a) ")")]
                [else (string-append "same_part(" (part a locals depth) ", " (part b locals depth) ")")]))]
       ;; of a package's own things, by the package's word for it; either may not be there
       [(and sona-ways? (memq (car x) '(eqv? eq? equal?)) (= 3 (length x)) (assoc (bare (or (try (lambda () (type-of (cadr x) locals))) "")) opaque-types))
        => (lambda (e)
             (let* ([side (lambda (a) (let ([t (type-of a locals)]) (cons (if (optional? a locals) (raw a locals depth) (v a)) (ends? t "?"))))]
                    [a (side (cadr x))] [b (side (caddr x))])
               (string-append "(" (if (cdr a) (string-append (car a) " != none && ") "") (if (cdr b) (string-append (car b) " != none && ") "")
                              (caddr e) "(" (car a) (if (cdr a) "!" "") ", " (car b) (if (cdr b) "!" "") "))")))]
       ;; two lists either of which may not be there, asked whether they are one and the same
       [(and sona-ways? (eq? (car x) 'eq?) (= 3 (length x)) (ends? (or (try (lambda () (type-of (cadr x) locals))) "") "[]?") (optional? (cadr x) locals) (optional? (caddr x) locals))
        (let ([a (raw (cadr x) locals depth)] [b (raw (caddr x) locals depth)])
          (string-append "((" a " == none) == (" b " == none) && (" a " == none || same_list(" a "! as ptr, " a "!.len, " b "! as ptr, " b "!.len)))"))]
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
       [(and sona-ways? (eq? (car x) 'not) (ends? (or (try (lambda () (type-of (cadr x) locals))) "") "?"))
        (string-append (if (optional? (cadr x) locals) (raw (cadr x) locals depth) (v (cadr x))) " == none")]
       [(eq? (car x) 'not) (let ([a (v (cadr x))]) (if (and (pair? (cadr x)) (not (lib-call? (cadr x) 'get))) (if (eq? (car (cadr x)) 'field) (string-append "!" a) (string-append "!(" a ")")) (string-append "!" a)))]
       ;; how many of a list pass a test
       ;; what is left of a list; the list itself where nothing goes, as his is
       [(and (eq? (car x) 'remp) (lambda? (cadr x)))
        (let ([r (or into (temp))] [xs (v (caddr x))])
          (line depth r " = make([]" (written (elem (type-of x locals))) ", 0)")
          (over (cadr x) (caddr x)
            (lambda (name list inner body)
              (line depth "for " (snake name) " in " list " {")
              (line (+ depth 1) "if !(" (truth body inner (+ depth 1)) ") { " r ".push(" (snake name) ") }")
              (line depth "}")))
          (line depth "if " r ".len == " xs ".len { " r " = " xs " }")
          r)]
       [(and (eq? (car x) 'length) (pair? (cadr x)) (eq? (car (cadr x)) 'filter) (lambda? (cadr (cadr x))))
        (let ([n (or into (temp))])
          (line depth n " = 0")
          (over (cadr (cadr x)) (caddr (cadr x))
            (lambda (name list inner body)
              (line depth "for " (snake name) " in " list " {")
              (line (+ depth 1) "if " (truth body inner (+ depth 1)) " { " n " = " n " + 1 }")
              (line depth "}")))
          n)]
       [(eq? (car x) 'length) (string-append (v (cadr x)) ".len")]
       [(and (eq? (car x) 'map) (lambda? (cadr x)))
        (let ([r (or into (temp))])
          (line depth r " = make([]" (written (elem (type-of x locals))) ", 0)")
          (over (cadr x) (caddr x)
            (lambda (name list inner body)
              (line depth "for " (snake name) " in " list " {")
              (line (+ depth 1) r ".push(" (value-as body (elem (type-of x locals)) inner (+ depth 1)) ")")
              (line depth "}")))
          r)]
       [(and (eq? (car x) 'filter) (lambda? (cadr x)))
        (let ([r (or into (temp))])
          (line depth r " = make([]" (written (elem (type-of x locals))) ", 0)")
          (over (cadr x) (caddr x)
            (lambda (name list inner body)
              (line depth "for " (snake name) " in " list " {")
              (line (+ depth 1) "if " (truth body inner (+ depth 1)) " { " r ".push(" (snake name) ") }")
              (line depth "}")))
          r)]
       [(eq? (car x) 'reverse)
        (let ([r (or into (temp))] [list (v (cadr x))] [i (temp)])
          (line depth r " = make([]" (written (elem (type-of x locals))) ", 0)")
          (line depth "for " i " in 0.." list ".len { " r ".push(" list "[" list ".len - 1 - " i "]) }")
          r)]
       [(and (eq? (car x) 'list) (tuple-of (type-of x locals))) (written-datum x locals depth)]
       [(eq? (car x) 'list)
        (let ([r (or into (temp))])
          (line depth r " = make([]" (written (elem (type-of x locals))) ", 0)")
          (for-each (lambda (a) (line depth r ".push(" (if sona-ways? (value-as a (elem (type-of x locals)) locals depth) (v a)) ")")) (cdr x))
          r)]
       [(and (eq? (car x) 'if) (= 4 (length x)))
        (let* ([test (truth (cadr x) locals depth)]
               [test (if (starts? test "if ") (let ([r (temp)]) (line depth r " = " test) r) test)]
               [whole (try (lambda () (type-of x locals)))]
               [ta (try (lambda () (type-of (caddr x) locals)))] [tb (try (lambda () (type-of (cadddr x) locals)))]
               [want (or want (and (member whole '("float" "Datum")) whole)
                         ;; two branches of two types: each is made what the whole is
                         (and sona-ways? whole ta tb (not (string=? ta tb)) (not (member whole '("int" "long" "bool" "string" "void" "nil" "El"))) whole))]
               [say (lambda (e) (if want (value-as e want locals (+ depth 1)) (value e locals (+ depth 1))))]
               [a (capture (lambda () (say (caddr x))))]
               [b (capture (lambda () (say (cadddr x))))])
          (if (and (string=? (car a) "") (string=? (car b) "") (not (and sona-ways? want (ends? want "?"))))
              (string-append "if " test " { " (cdr a) " } else { " (cdr b) " }")
              (let ([r (or into (temp))])
                (when (and sona-ways? want (ends? want "?")) (line depth "let " r ": " (written want) " = none"))
                (line depth "if " test " {")
                (display (car a) out) (line (+ depth 1) r " = " (cdr a))
                (line depth "} else {")
                (display (car b) out) (line (+ depth 1) r " = " (cdr b))
                (line depth "}")
                r)))]
       ;; (reactive/get cell): a signal is its var, a computed value its function
       [(equal? (car x) '(lib get)) (v (cadr x))]
       [(and (symbol? (car x)) (memq (hashtable-ref kinds (car x) #f) '(fn event command view computed)) (or scope (not (needs-scope? (car x)))))
        (string-append (fn-name (car x)) "("
          (join (append (filter values
                          (map (lambda (a t) (cond [(and t (string=? t "tree")) #f]   ; there is one tree here
                                                   
                                                   [(and t (or sona-ways? (ends? t "?") (union? t) (member t '("float" "long" "Msg" "string" "bool" "int" "Datum" "int[]" "float[]")))) (value-as a t locals depth)] [else (v a)]))
                               (cdr x) (or (types-given (car x)) (map (lambda (a) #f) (cdr x)))))
                        (if (needs-scope? (car x)) (list scope) '())) ", ") ")")]
       [else (string-append "/* untranslated: " (str x) " */")])]))

;; ---- elements ----

(define (quoted? x) (and (pair? x) (eq? (car x) 'quote) (symbol? (cadr x))))
(define (word x) (str (symbol->string (cadr x))))
(define (lib-call? x name) (and (pair? x) (equal? (car x) (list 'lib name))))
(define (no x) (string-append "/* untranslated: " (str x) " */"))
;; An argument of a constructor, by what the manifest calls it
;; Whether the app derives a theme whose spaces between things are its own,
;; '(space sm 10): a gap or a padding by name is then the theme's the element
;; is in, told as the view is laid out, and not Night's
(define themed-gaps? #f)
(define (own-gaps? x)
  (and (pair? x)
       (or (and (eq? (car x) 'quote) (pair? (cdr x)) (pair? (cadr x)) (list? (cadr x)) (= 3 (length (cadr x))) (eq? (car (cadr x)) 'space) (memq (cadr (cadr x)) '(xs sm md lg xl)) #t)
           (own-gaps? (car x)) (own-gaps? (cdr x)))))
(define (argument role x locals depth)
  (define (v) (value x locals depth))
  (define (token f) (cond [(number? x) (float x)] [(quoted? x) (string-append f "(" (word x) ")")] [else (v)]))
  (cond
    [(string=? role "key")
     (cond [(quoted? x) (word x)]
           [(and (integer? x) (exact? x)) (str (number->string x))]
           [(string=? (type-of x locals) "string") (v)]
           [(and sona-ways? (optional? x locals)) (string-append "\"${" (raw x locals depth) (if (string=? (type-of x locals) "string?") " ?? \"#f\"}\"" " ?? 0}\""))]
           [(ends? (type-of x locals) "?") (string-append "\"${" (v) " ?? 0}\"")]
           [else (string-append "\"${" (v) "}\"")])]
    [(member role '("gap" "padding" "pad" "start" "top" "end" "bottom")) (token (if themed-gaps? "theme_space" "space"))]
    [(string=? role "radius") (token "radius")]
    [(string=? role "size") (if x (token "type_size") "0.0")]
    [(member role '("weight" "color")) (cond [(not x) "\"\""] [(quoted? x) (word x)] [else (no x)])]
    [(string=? role "goal") (value-as x "float" locals depth)]
    ;; a curve by the name the theme has for it, or none: 'bounce, or #f
    [(and (string=? role "curve") (eq? x #f)) "curve_named(none)"]
    [(and (string=? role "curve") (not (quoted? x)) (member (try (lambda () (type-of x locals))) '("string" "string?")))
     (string-append "curve_named(" (if (optional? x locals) (raw x locals depth) (v)) ")")]
    [(and (string=? role "curve") (not (quoted? x))) (v)]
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
     (cond [(and (lib-call? x 'event-fn) (quoted? (cadr x))) (message (cadr (cadr x)) (cddr x) locals depth)]
           ;; (fn [v] (list event v)): a message whose tag is told as the app runs
           [(and (pair? x) (eq? (car x) 'lambda) (= 1 (length (cadr x))) (pair? (caddr x)) (eq? (car (caddr x)) 'list) (= 3 (length (caddr x)))
                 (symbol? (cadr (caddr x))) (eq? (caddr (caddr x)) (car (cadr x))))
            (string-append "msg(" (value (cadr (caddr x)) locals depth) ")")]
           [else (no x)])]
    [(string=? role "flag") (truth x locals depth)]
    ;; (list key): a message whose tag is told as the app runs, and carries nothing
    [(and (string=? role "message") (pair? x) (eq? (car x) 'list) (= 2 (length x)) (symbol? (cadr x)) (equal? (try (lambda () (type-of (cadr x) locals))) "string"))
     (string-append "msg(" (value (cadr x) locals depth) ")")]
    [(string=? role "message") (some-message x locals depth)]
    [(member role '("name" "text" "title")) (value-as x "string" locals depth)]
    [(string=? role "selected?") (truth x locals depth)]
    [(member role '("checked?" "pending?" "submit")) (v)]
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
        [(equal? (type-of x locals) "Theme") (value x locals depth)]
        [else (no x)]))
;; What moi_ui.ae calls a constructor: its name, but where Aether has that
;; word for its own
(define (builder name) (case name [(switch) "switch_button"] [(inert) "inert_element"] [else (snake name)]))
;; moi_ui.ae's words so far
(define known '(inset surface column row scroll-view spacer label button text-button icon-button checkmark
                size keyed selected typography corner-radius transition
                content-padding scroll-indicators live-region
                form field checkbox status disabled
                stack at offset themed type-style switch radio slider progress-bar
                animate autofocus on-submit on-back inert
                chip search-field text-area accessible-name clip-children))
;; The elements a list is of: each in turn, and a map's once for each of
;; what it maps over
(define (children depth x locals)
  (cond
    [(equal? x '(quote ())) (void)]
    [(and (pair? x) (eq? (car x) 'list)) (for-each (lambda (k) (element depth k locals)) (cdr x))]
    [(and (pair? x) (eq? (car x) 'append)) (for-each (lambda (k) (children depth k locals)) (cdr x))]
    ;; (i18n/orient locale (list a b c)): the other way round where the language is written so
    [(and (lib-head? x 'i18n/orient) (= 3 (length x)) (pair? (caddr x)) (eq? (car (caddr x)) 'list))
     (line depth "if moi_i18n.direction(" (value (cadr x) locals depth) ") == \"rtl\" {")
     (for-each (lambda (k) (element (+ depth 1) k locals)) (reverse (cdr (caddr x))))
     (line depth "} else {")
     (for-each (lambda (k) (element (+ depth 1) k locals)) (cdr (caddr x)))
     (line depth "}")]
    [(and (pair? x) (eq? (car x) 'cons)) (element depth (cadr x) locals) (children depth (caddr x) locals)]
    ;; those of one list or of another
    [(and (pair? x) (eq? (car x) 'if) (= 4 (length x)))
     (line depth "if " (truth (cadr x) locals depth) " {")
     (children (+ depth 1) (caddr x) (narrowed (cadr x) #t locals))
     (unless (equal? (cadddr x) '(quote ()))
       (line depth "} else {")
       (children (+ depth 1) (cadddr x) (narrowed (cadr x) #f locals)))
     (line depth "}")]
    [(and (pair? x) (eq? (car x) 'map) (pair? (cadr x)) (eq? (car (cadr x)) 'lambda) (= 1 (length (cadr (cadr x)))))
     (let ([name (car (cadr (cadr x)))])
       (line depth "for " (snake name) " in " (value (caddr x) locals depth) " {")
       (element (+ depth 1) (caddr (cadr x)) (cons (cons name (elem (type-of (caddr x) locals))) locals))
       (line depth "}"))]
    ;; two lists gone along together, as far as the first goes
    [(and (pair? x) (eq? (car x) 'map) (= 4 (length x)) (pair? (cadr x)) (eq? (car (cadr x)) 'lambda) (= 2 (length (cadr (cadr x)))))
     (let* ([each (lambda (e) (let ([text (value e locals depth)]) (if (symbol? e) text (let ([r (temp)]) (line depth r " = " text) r))))]
            [xs (each (caddr x))] [ys (each (cadddr x))] [i (temp)] [ps (cadr (cadr x))]
            [ts (list (elem (type-of (caddr x) locals)) (elem (type-of (cadddr x) locals)))]
            [names (map (lambda (p t) (own-name p t locals)) ps ts)])
       (line depth "for " i " in 0.." xs ".len {")
       (line (+ depth 1) (snake (car names)) " = " xs "[" i "]")
       (line (+ depth 1) (snake (cadr names)) " = " ys "[" i "]")
       (element (+ depth 1) (subst (caddr (cadr x)) (map cons ps names)) (append (map cons names ts) locals))
       (line depth "}"))]
    [else (untranslated depth x)]))
;; An element a package here makes: moi's word for it, the package's, and what
;; each of its arguments is
(define package-elements
  '((swatches/swatch-button "moi_swatches.swatch_button" ("key" "int" "flag" "message"))))
;; '((night . "Night") (day . "Day")), the choices a control offers: the keys
;; and what each is called, as two lists, or #f where it is not written out
(define (options-text x locals depth)
  (let ([items (and (pair? x) (eq? (car x) 'quote) (cadr x))])
    (cond [(and (list? items) (pair? items)
                (for-all (lambda (p) (and (pair? p) (or (symbol? (car p)) (string? (car p))) (string? (cdr p)))) items))
           (string-append "[" (join (map (lambda (p) (str (if (symbol? (car p)) (symbol->string (car p)) (car p)))) items) ", ") "], ["
                          (join (map (lambda (p) (quoted-text (cdr p))) items) ", ") "]")]
          ;; the app's own (def rooms '((loft . "Loft") ...)), by name
          [(equal? (try (lambda () (type-of x locals))) "FieldError[]")
           (let ([v (value x locals depth)]) (string-append "option_keys(" v "), option_labels(" v ")"))]
          [else #f])))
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
            [xs (value items locals depth)] [i (temp)]
            [inner (cons (cons item (elem (type-of items locals))) locals)])
       (line depth "lazy_column(" (argument "key" (cadr x) locals depth) ", " xs ".len, "
             (if (= (length x) 6) (value-as (list-ref x 5) "float" locals depth) "56.0") ") callback |" i ": int| {")
       (line (+ depth 1) (snake item) " = " xs "[" i "]")
       (line (+ depth 1) "keyed(" (argument "key" (if (eq? key-of 'values) item (simplify (list key-of item))) inner (+ depth 1)) ") {")
       (element (+ depth 2) (caddr render) inner)
       (line (+ depth 1) "}")
       (line depth "}"))]
    ;; a lazy column whose rows are as high as they measure: (lazy-column key
    ;; items key-of (fn [item width] ...) (estimated-height h revision))
    [(and (lib-call? x 'lazy-column) (= (length x) 6) (pair? (list-ref x 4)) (eq? (car (list-ref x 4)) 'lambda)
          (= 2 (length (cadr (list-ref x 4)))) (lib-head? (list-ref x 5) 'estimated-height))
     (let* ([items (caddr x)] [key-of (cadddr x)] [render (list-ref x 4)] [item (car (cadr render))] [wide (cadr (cadr render))]
            [xs (let ([text (value items locals depth)]) (if (symbol? items) text (let ([r (temp)]) (line depth r " = " text) r)))] [i (temp)]
            [inner (cons* (cons item (elem (type-of items locals))) (cons wide "float") locals)])
       (let ([keys (temp)] [k (temp)])
         (line depth keys " = |" k ": int| {")
         (in-closure
           (line (+ depth 1) (snake item) " = " xs "[" k "]")
           (line (+ depth 1) "return " (argument "key" (if (eq? key-of 'values) item (simplify (list key-of item))) inner (+ depth 1))))
         (line depth "}")
         (line depth "measured_column(" (argument "key" (cadr x) locals depth) ", " xs ".len, " (value-as (cadr (list-ref x 5)) "float" locals depth) ", " keys ") callback |" i ": int, " (snake wide) ": float| {"))
       (in-closure
         (line (+ depth 1) (snake item) " = " xs "[" i "]")
         (line (+ depth 1) "keyed(" (argument "key" (if (eq? key-of 'values) item (simplify (list key-of item))) inner (+ depth 1)) ") {")
         (element (+ depth 2) (caddr render) inner)
         (line (+ depth 1) "}"))
       (line depth "}"))]
    ;; ((lib revised) deps el): what a memo was of, and with it what says how high its rows are taken to be
    [(and (lib-head? x 'revised) (= 3 (length x)))
     (let* ([el (caddr x)] [extent (and (lib-head? el 'lazy-column) (= 6 (length el)) (list-ref el 5))]
            [deps (value-as (cadr x) "Datum" locals depth)]
            [revision (if (and extent (= 3 (length extent))) (string-append " ${datum_text(" (part (caddr extent) locals depth) ")}") "")])
       (line depth "revised(\"${datum_text(" deps ")}" revision "\") {")
       (element (+ depth 1) el locals)
       (line depth "}"))]
    ;; moi/controls: a card is a solid panel
    [(and (lib-head? x 'card) (memv (length x) '(3 4)))
     (element depth `((lib surface) ,(cadr x) 'solid ,(if (= 4 (length x)) (caddr x) ''md) ,(car (last-pair x))) locals)]
    ;; two things side by side, or one under the other where it is narrow
    [(and (lib-head? x 'split-view) (= 7 (length x)))
     (line depth "split_view(" (argument "key" (cadr x) locals depth) ", " (join (map (lambda (a) (value-as a "float" locals depth)) (list-head (cddr x) 3)) ", ") ") {")
     (element (+ depth 1) (list-ref x 5) locals)
     (element (+ depth 1) (list-ref x 6) locals)
     (line depth "}")]
    ;; (controls/grid key width minimum height gap children)
    [(and (lib-head? x 'grid) (= 7 (length x)))
     (line depth "grid(" (argument "key" (cadr x) locals depth) ", " (join (map (lambda (a) (value-as a "float" locals depth)) (list-head (cddr x) 4)) ", ") ") {")
     (children (+ depth 1) (list-ref x 6) locals)
     (line depth "}")]
    [(and (lib-head? x 'list-tile) (= 5 (length x)))
     (line depth "list_tile(" (argument "key" (cadr x) locals depth) ", " (value-as (caddr x) "string" locals depth) ", "
           (if (cadddr x) (value-as (cadddr x) "string" locals depth) "\"\"") ", " (argument "message" (list-ref x 4) locals depth) ")")]
    [(and (lib-head? x 'date-picker) (memv (length x) '(5 6)))
     (line depth "date_picker(" (argument "key" (cadr x) locals depth) ", " (value-as (caddr x) "string" locals depth) ", " (value-as (cadddr x) "int[]" locals depth) ", "
           (argument "change" (list-ref x 4) locals depth) (if (= 6 (length x)) (string-append ", " (value-as (list-ref x 5) "int" locals depth)) "") ")")]
    [(and (lib-head? x 'time-picker) (= 5 (length x)))
     (line depth "time_picker(" (argument "key" (cadr x) locals depth) ", " (value-as (caddr x) "string" locals depth) ", " (value-as (cadddr x) "int" locals depth) ", "
           (argument "change" (list-ref x 4) locals depth) ")")]
    [(and (lib-head? x 'dropdown) (= 8 (length x)) (options-text (cadddr x) locals depth))
     => (lambda (items)
          (line depth "dropdown(" (argument "key" (cadr x) locals depth) ", " (value-as (caddr x) "string" locals depth) ", " items ", " (value-as (list-ref x 4) "string" locals depth) ", "
                (truth (list-ref x 5) locals depth) ", " (argument "message" (list-ref x 6) locals depth) ", " (argument "change" (list-ref x 7) locals depth) ")"))]
    [(and (lib-head? x 'navigation-bar) (= 5 (length x)) (options-text (caddr x) locals depth))
     => (lambda (items)
          (line depth "navigation_bar(" (argument "key" (cadr x) locals depth) ", " items ", " (value-as (cadddr x) "string" locals depth) ", " (argument "change" (list-ref x 4) locals depth) ")"))]
    [(and (lib-head? x 'toast) (= 3 (length x)))
     (line depth "toast(" (argument "key" (cadr x) locals depth) ", " (value-as (caddr x) "string" locals depth) ")")]
    [(and (lib-head? x 'snackbar) (= 5 (length x)))
     (line depth "snackbar(" (argument "key" (cadr x) locals depth) ", " (value-as (caddr x) "string" locals depth) ", " (value-as (cadddr x) "string" locals depth) ", " (argument "message" (list-ref x 4) locals depth) ")")]
    ;; a drawer at one side of what is there, when there is one
    [(and (lib-head? x 'drawer) (memv (length x) '(6 7)) (quoted? (list-ref x 5)))
     (line depth "modal_layer(" (argument "key" (cadr x) locals depth) ", " (word (list-ref x 5)) ", " (some-message (list-ref x 4) locals depth) ") {")
     (line (+ depth 1) "modal_page() {")
     (element (+ depth 2) (caddr x) locals)
     (line (+ depth 1) "}")
     (maybe-element (+ depth 1) (cadddr x) locals "modal_panel()")
     (line depth "}")]
    ;; moi/navigation/ui: a dialog or a sheet over what is there, when there is one
    [(and (or (lib-head? x 'navui/dialog) (lib-head? x 'navui/bottom-sheet) (lib-head? x 'dialog) (lib-head? x 'bottom-sheet)) (memv (length x) '(5 6)))
     (line depth "modal_layer(" (argument "key" (cadr x) locals depth) ", " (if (or (lib-head? x 'navui/dialog) (lib-head? x 'dialog)) "\"dialog\"" "\"sheet\"") ", " (some-message (list-ref x 4) locals depth) ") {")
     (line (+ depth 1) "modal_page() {")
     (element (+ depth 2) (caddr x) locals)
     (line (+ depth 1) "}")
     (maybe-element (+ depth 1) (cadddr x) locals "modal_panel()")
     (line depth "}")]
    ;; the visits of a navigation, the one on top drawn by (fn [visit] ...)
    [(and (lib-head? x 'navui/host) (= 5 (length x)) (lambda-of-one? (list-ref x 4)))
     (let* ([f (list-ref x 4)] [visit (car (cadr f))])
       (line depth "nav_host(" (argument "key" (cadr x) locals depth) ", " (value (caddr x) locals depth) ", " (value-as (cadddr x) "float" locals depth) ") callback |" (snake visit) ": Part| {")
       (in-closure (element (+ depth 1) (caddr f) (cons (cons visit "Visit") locals)))
       (line depth "}"))]
    [(and (lib-head? x 'navui/tabs) (= 4 (length x)) (lambda-of-one? (cadddr x)))
     (let* ([f (cadddr x)] [tab (car (cadr f))])
       (line depth "nav_tabs(" (argument "key" (cadr x) locals depth) ", " (value (caddr x) locals depth) ") callback |" (snake tab) ": string| {")
       (in-closure (fluid-let ([giving #f]) (result (+ depth 1) (caddr f) (cons (cons tab "string") locals) "string")))
       (line depth "}"))]
    ;; moi/controls
    [(and (lib-head? x 'safe-content) (= 4 (length x)))
     (line depth "safe_content(" (argument "key" (cadr x) locals depth) ", " (value (caddr x) locals depth) ") {")
     (element (+ depth 1) (cadddr x) locals)
     (line depth "}")]
    [(and (lib-head? x 'sheet-panel) (= 6 (length x)))
     (line depth "sheet_panel(" (argument "key" (cadr x) locals depth) ", " (value (caddr x) locals depth) ", " (value (cadddr x) locals depth) ", " (value-as (list-ref x 4) "float" locals depth) ") {")
     (element (+ depth 1) (list-ref x 5) locals)
     (line depth "}")]
    ;; (controls/loading key status (fn [] el)): the status while there is one, then el
    [(and (lib-head? x 'loading) (= 4 (length x)) (thunk? (cadddr x)))
     (let ([status (let ([text (value (caddr x) locals depth)]) (if (symbol? (caddr x)) (raw (caddr x) locals depth) text))])
       (line depth "if " status " != none {")
       (line (+ depth 1) "loading_status(" (argument "key" (cadr x) locals depth) ", " status "!)")
       (line depth "} else {")
       (line (+ depth 1) "loaded_content(" (argument "key" (cadr x) locals depth) ") {")
       (element (+ depth 2) (caddr (cadddr x)) locals)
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
       (in-closure
         (effect (+ depth 1) (if (eq? node given) (caddr (cadr x)) (subst (caddr (cadr x)) (list (cons given node)))) (cons* (cons node "int") (cons (car (cadr (cadr x))) "tree") locals)))
       (line depth "}")
       (element depth (caddr x) locals))]
    [(and (lib-head? x 'canvas-leaf) (= 2 (length x))) (line depth "canvas(" (argument "key" (cadr x) locals depth) ")")]
    ;; (view/gestures (fn [e] ...) el): a message for what is done to it, or none
    [(and (lib-head? x 'gestures) (= 3 (length x)) (lambda-of-one? (cadr x)))
     (let* ([given (car (cadr (cadr x)))] [e (if (made? given) 'event given)])
       (line depth "gestures() callback |" (snake e) ": Msg| {")
       (in-closure
         (line (+ depth 1) "return " (some-message (subst (caddr (cadr x)) (list (cons given e))) (cons (cons e "Msg") locals) (+ depth 1))))
       (line depth "}")
       (element depth (caddr x) locals))]
    ;; (view/slider-preview (state/event-fn :preview-seek) slider): told where it is while it is dragged
    [(and (lib-head? x 'slider-preview) (= 3 (length x)) (lib-call? (cadr x) 'event-fn) (quoted? (cadr (cadr x))))
     (line depth "slider_preview(" (message (cadr (cadr (cadr x))) (cddr (cadr x)) locals depth) ") {")
     (element (+ depth 1) (caddr x) locals)
     (line depth "}")]
    ;; (view/field-content leading trailing field): a field with something before or after what is typed
    [(and (lib-head? x 'field-content) (= 4 (length x)))
     (line depth "field_content() {")
     (maybe-element (+ depth 1) (cadr x) locals "field_leading()")
     (element (+ depth 1) (cadddr x) locals)
     (maybe-element (+ depth 1) (caddr x) locals "field_trailing()")
     (line depth "}")]
    ;; (tree/modal-layer key base panel dismiss style outside?): a panel over a page, when there is one
    [(and (lib-head? x 'modal-layer) (= 7 (length x)) (quoted? (list-ref x 5)))
     (line depth "modal_layer(" (argument "key" (cadr x) locals depth) ", " (word (list-ref x 5)) ", " (some-message (list-ref x 4) locals depth) ") {")
     (line (+ depth 1) "modal_page() {")
     (element (+ depth 2) (caddr x) locals)
     (line (+ depth 1) "}")
     (maybe-element (+ depth 1) (cadddr x) locals "modal_panel()")
     (line depth "}")]
    [(and (lib-head? x 'on-wheel) (= 3 (length x)))
     (when (made-function? (cadr x))
       (line depth "on_wheel() callback |wheel_dy: float, wheel_x: float, wheel_y: float| {")
       (in-closure
         (line (+ depth 1) "return " (some-message (made-gives (cadr x) '(wheel-dy wheel-x wheel-y)) (append '((wheel-dy . "float") (wheel-x . "float") (wheel-y . "float")) locals) (+ depth 1))))
       (line depth "}"))
     (element depth (caddr x) locals)]
    ;; (view/presence key open? in out el): there when it is open. What it
    ;; comes and goes by is not kept: nothing here moves
    [(and (lib-head? x 'make-presence) (= 5 (length x)) (let ([e (list-ref x 4)]) (and (pair? e) (eq? (car e) 'if) (eq? (cadddr e) #f))))
     (line depth "presence(" (argument "key" (cadr x) locals depth) ") {")
     (element (+ depth 1) (let ([e (list-ref x 4)]) `(if ,(cadr e) ,(caddr e) (void))) locals)
     (line depth "}")]
    [(and (lib-head? x 'scroll-request) (= 5 (length x)))
     (line depth "scroll_request(" (truth (cadr x) locals depth) ", " (value-as (caddr x) "float" locals depth) ", " (value (cadddr x) locals depth) ") {")
     (element (+ depth 1) (list-ref x 4) locals)
     (line depth "}")]
    ;; what a reader is told of an element, and how a field is typed in and what is wrong in it
    [(and (or (lib-head? x 'semantic-group) (lib-head? x 'accessible-description) (lib-head? x 'tooltip)) (= 3 (length x)))
     (line depth (snake (cadar x)) "(" (value-as (cadr x) "string" locals depth) ") {")
     (element (+ depth 1) (caddr x) locals)
     (line depth "}")]
    [(and (lib-head? x 'decorative) (= 3 (length x)))
     (line depth "decorative(" (truth (cadr x) locals depth) ") {")
     (element (+ depth 1) (caddr x) locals)
     (line depth "}")]
    [(and (lib-head? x 'input-mode) (= 3 (length x)))
     (line depth "input_mode(" (if (quoted? (cadr x)) (word (cadr x)) (value-as (cadr x) "string" locals depth)) ") {")
     (element (+ depth 1) (caddr x) locals)
     (line depth "}")]
    [(and (lib-head? x 'validation-error) (= 3 (length x)))
     (line depth "validation_error(" (value-as (cadr x) "string?" locals depth) ") {")
     (element (+ depth 1) (caddr x) locals)
     (line depth "}")]
    ;; (ui's (animate :move)): the curve the theme has by that name, spring being bounce
    [(and (lib-head? x 'transition) (lib-call? (cadr x) 'curve) (quoted? (cadr (cadr x))))
     (element depth (list (car x) (if (eq? (cadr (cadr (cadr x))) 'spring) ''bounce (cadr (cadr x))) (caddr x)) locals)]
    ;; (controls/segmented key items value choose): a button for each of the items
    [(and (lib-head? x 'segmented) (= 5 (length x)) (options-text (caddr x) locals depth))
     => (lambda (items)
          (line depth "segmented(" (argument "key" (cadr x) locals depth) ", " items ", " (value-as (cadddr x) "string" locals depth) ", " (argument "change" (list-ref x 4) locals depth) ")"))]
    ;; a transition by a curve of the app's own
    [(and (lib-head? x 'transition) (eq? (cadr x) #f)) (element depth (caddr x) locals)]
    [(and (lib-head? x 'transition) (not (quoted? (cadr x))))
     (line depth "transition_by(" (value (cadr x) locals depth) ") {")
     (element (+ depth 1) (caddr x) locals)
     (line depth "}")]
    [(and (lib-head? x 'inert) (not (string=? (type-of (cadr x) locals) "bool")))
     (line depth "inert_element(" (truth (cadr x) locals depth) ") {")
     (element (+ depth 1) (caddr x) locals)
     (line depth "}")]
    [(and (pair? x) (pair? (car x)) (eq? (caar x) 'lib) (assq (cadar x) package-elements))
     => (lambda (e)
          (if (not (= (length (cdr x)) (length (caddr e)))) (untranslated depth x)
              (line depth (cadr e) "(" (join (map (lambda (role a) (if (string=? role "int") (value-as a "int" locals depth) (argument role a locals depth))) (caddr e) (cdr x)) ", ") ")")))]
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

;; An element that may not be there, (and open? el) or (or a b) of such: in
;; what wrap makes when it is
(define (maybe-element depth x locals wrap)
  (cond [(eq? x #f) (void)]
        [(and (pair? x) (eq? (car x) 'if) (= 4 (length x)))
         (line depth "if " (truth (cadr x) locals depth) " {")
         (maybe-element (+ depth 1) (caddr x) locals wrap)
         (unless (eq? (cadddr x) #f) (line depth "} else {") (maybe-element (+ depth 1) (cadddr x) locals wrap))
         (line depth "}")]
        [(and (pair? x) (eq? (car x) 'or-else) (pair? (cadr x)) (eq? (car (cadr x)) 'if) (= 4 (length (cadr x))) (eq? (cadddr (cadr x)) #f))
         (maybe-element depth `(if ,(cadr (cadr x)) ,(caddr (cadr x)) ,(caddr x)) locals wrap)]
        [else (line depth wrap " {") (element (+ depth 1) x locals) (line depth "}")]))

;; A colour written out, or worked out
(define (colour c locals depth) (if (and (integer? c) (exact? c)) (string-append "0x" (string-downcase (number->string c 16))) (value c locals depth)))

;; What an update's arm does before its result
(define (effect depth x locals)
  (cond
    ;; what a painter draws with: moi/canvas's words. What is drawn in (fn []
    ;; ...) is moved, turned or faint, and what comes after it is not
    [(and (pair? x) (member (car x) '((lib translate) (lib scale) (lib rotate) (lib opacity))) (thunk? (car (last-pair x))))
     (line depth "canvas_" (symbol->string (cadr (car x))) "(" (join (map (lambda (a) (value-as a "float" locals depth)) (list-head (cdr x) (- (length x) 2))) ", ") ")")
     (effect depth (caddr (car (last-pair x))) locals)
     (line depth "canvas_restore()")]
    [(and (lib-head? x 'clip) (= 3 (length x)) (thunk? (caddr x)))
     (line depth "canvas_clip(" (value (cadr x) locals depth) ")")
     (effect depth (caddr (caddr x)) locals)
     (line depth "canvas_unclip()")]
    ;; what is behind everything else, drawn once and kept: (canvas/backdrop colour key (fn [] ...)),
    ;; and a layer of it that is drawn or only made ready
    [(and (lib-head? x 'backdrop) (= 4 (length x)) (thunk? (cadddr x)))
     (line depth "canvas_backdrop(" (colour (cadr x) locals depth) ")")
     (effect depth (caddr (cadddr x)) locals)]
    [(and (lib-head? x 'backdrop-layer) (= 4 (length x)) (thunk? (cadddr x)))
     (line depth "if canvas_backdrop_layer(" (value (caddr x) locals depth) ") {")
     (effect (+ depth 1) (caddr (cadddr x)) locals)
     (line depth "}")]
    [(and (lib-head? x 'label) (memv (length x) '(6 7)))
     (let ([args (map (lambda (a) (value-as a "float" locals depth)) (list-head (cdr x) 3))])
       (line depth "canvas_label(" (join args ", ") ", " (colour (list-ref x 4) locals depth) ", " (value (list-ref x 5) locals depth)
             (if (= 7 (length x)) (string-append ", " (value (list-ref x 6) locals depth)) "") ")"))]
    ;; a file written by what (fn [p] ...) puts in p, all at once at the end
    [(and (pair? x) (eq? (car x) 'call-with-output-file) (lambda-of-one? (caddr x)) (equal? (cadddr x) '(quote replace)))
     (let ([p (own-name (car (cadr (caddr x))) "ptr" locals)] [path (value (cadr x) locals depth)])
       (line depth (snake p) " = strbuilder.new(0)")
       (effect depth (subst (caddr (caddr x)) (list (cons (car (cadr (caddr x))) p))) (cons (cons p "ptr") locals))
       (line depth "save_file(" path ", strbuilder.finish(" (snake p) "))"))]
    ;; (write x), in what is being put together as a string
    [(and (pair? x) (eq? (car x) 'write) (= 2 (length x)) sink)
     (line depth sink " = \"${" sink "}${datum_text(" (value-as (cadr x) "Datum" locals depth) ")}\"")]
    ;; (vector-set! v i x), of a vector whose things are all of a kind
    [(and (pair? x) (eq? (car x) 'vector-set!) (= 4 (length x)) (symbol? (cadr x)) (ends? (or (try (lambda () (type-of (cadr x) locals))) "") "[]"))
     (line depth (var-name (cadr x) locals) "[" (value-as (caddr x) "int" locals depth) "] = " (value-as (cadddr x) (elem (type-of (cadr x) locals)) locals depth))]
    [(and (pair? x) (eq? (car x) 'vector-set!) (= 4 (length x)) (symbol? (cadr x)) (datum? (cadr x) locals))
     (line depth (snake (cadr x)) ".parts[" (value (caddr x) locals depth) "] = " (part (cadddr x) locals depth))]
    [(or (lib-head? x 'db/execute!) (lib-head? x 'db/query)) (line depth (value x locals depth))]
    ;; (async/flush key seconds): what that work has not done yet is waited for, so long at most
    [(and (lib-head? x 'flush) (= 3 (length x)) (quoted? (cadr x))) (line depth "flush_work(" (word (cadr x)) ", " (value-as (caddr x) "float" locals depth) ")")]
    ;; (database/perform key root file (list migrate! ...) (fn [db report stopped?] ...)):
    ;; the file opened on a thread of the pool, brought up to date by the
    ;; migrations it has not had, the work done and the file closed; work for
    ;; one file is done in the order it was asked for
    [(and (lib-head? x 'db/perform) (= 6 (length x)) (db-work? x))
     (let* ([work (list-ref x 5)] [db (car (cadr work))] [here (cons (cons db "Db") locals)] [d (+ depth 1)]
            [root (value (caddr x) locals depth)] [file (value (cadddr x) locals depth)] [ms (cdr (list-ref x 4))] [n (length ms)])
       (line depth "perform_in(" (value (cadr x) locals depth) ", \"sqlite ${" root "} ${" file "}\") callback |stopped: @keep fn| {")
       (in-closure
         (line d (snake db) " = moi_database.open(" root ", " file ")")
         (line d "try {")
         (line (+ d 1) "version = moi_database.migrating(" (snake db) ", " n ")")
         (for-each (lambda (m i)
                     (line (+ d 1) "if version <= " i " {")
                     (line (+ d 2) (fn-name m) "(" (snake db) ")")
                     (line (+ d 2) "moi_database.migrated(" (snake db) ", " (+ i 1) ")")
                     (line (+ d 1) "}"))
                   ms (iota n))
         (line (+ d 1) "moi_database.ready(" (snake db) ")")
         (line (+ d 1) "given = no_part()")
         (line (+ d 1) "if !holds(stopped) {")
         (let ([given (part (caddr work) here (+ d 2))]) (line (+ d 2) "given = " given))
         (line (+ d 1) "}")
         (line (+ d 1) "moi_database.close(" (snake db) ")")
         (line (+ d 1) "return given")
         (line d "} catch why {")
         (line (+ d 1) "moi_database.abandon(" (snake db) ")")
         (line (+ d 1) "panic(why)")
         (line d "}"))
       (line depth "}"))]
    [(and (pair? x) (eq? (car x) 'write) (= 3 (length x))) (line depth "write_datum(" (snake (caddr x)) ", " (value-as (cadr x) "Datum" locals depth) ")")]
    [(and (pair? x) (eq? (car x) 'newline) (= 2 (length x))) (line depth "strbuilder.append(" (snake (cadr x)) ", \"\\n\")")]
    [(and (pair? x) (eq? (car x) 'hashtable-set!) (table-type? (or (try (lambda () (type-of (cadr x) locals))) "")))
     (let ([k (value-as (caddr x) "string" locals depth)] [n (snake (cadr x))] [keys (table-keys (cadr x) locals)])
       (if (string=? keys n)
           (line depth "if !has_text(" n ", " k ") { " n ".push(" k ") }")
           (let ([i (temp)] [val (value-as (cadddr x) (table-holds (type-of (cadr x) locals)) locals depth)])
             (line depth i " = text_index(" keys ", " k ")")
             (line depth "if " i " < 0 { " keys ".push(" k ")  " n ".push(" val ") } else { " n "[" i "] = " val " }"))))]
    [(and (pair? x) (eq? (car x) 'hashtable-set!) (eq? #t (cadddr x))) (line depth (snake (cadr x)) ".push(" (value-as (caddr x) "int" locals depth) ")")]
    [(raises? x) (line depth "panic(" (str (string-append (symbol->string (cadr (cadr x))) ": " (caddr x))) ")")]
    ;; (guard (e [else #f]) ...), of something done: whatever is raised in there is let go
    [(and (pair? x) (eq? (car x) '$guard) (null? (cdr (cadr (caddr x)))))
     (line depth "try {")
     (effect (+ depth 1) (caddr (cadddr x)) locals)
     (line depth "} catch why {")
     (unless (or (not (pair? (caddr (caddr x)))) ) (effect (+ depth 1) (caddr (caddr x)) locals))
     (line depth "}")]
    [(equal? x '((lib haptic-effect))) (line depth "haptic()")]
    ;; a box filled from one colour to another
    [(and (lib-head? x 'rounded-rect) (= 4 (length x)) (lib-head? (cadddr x) 'linear-gradient) (= 4 (length (cadddr x))) (quoted? (cadr (cadddr x))))
     (let ([g (cadddr x)])
       (line depth "canvas_gradient_rect(" (value (cadr x) locals depth) ", " (value-as (caddr x) "float" locals depth) ", "
             (if (eq? (cadr (cadr g)) 'horizontal) "1" "0") ", " (value (caddr g) locals depth) ", " (value (cadddr g) locals depth) ")"))]
    ;; an effect that is given moi's send!, and what it sends
    [(and (symbol? x) (eq? (hashtable-ref kinds x #f) 'sender)) (line depth (fn-name x) "()")]
    [(and (pair? x) (symbol? (car x)) (equal? (cond [(assq (car x) locals) => cdr] [else #f]) "send") (= 2 (length x)))
     (line depth "post(" (value (cadr x) locals depth) ")")]
    [(and (lib-head? x 'sound/play!) (= 4 (length x)) (equal? (caddr x) '(quote volume)))
     (line depth "moi_sound.play(" (value (cadr x) locals depth) ", " (value-as (cadddr x) "float" locals depth) ")")]
    ;; (fn [_] ...), among the effects asked for: what is to be done
    [(and (pair? x) (eq? (car x) 'lambda) (= 1 (length (cadr x))) (not (memq (car (cadr x)) (free (caddr x))))) (effect depth (caddr x) locals)]
    ;; two lists gone along together, as far as the first goes
    [(and (pair? x) (eq? (car x) 'for-each) (= 4 (length x)) (= 2 (length (cadr (cadr x)))))
     (let* ([each (lambda (e) (let ([text (value e locals depth)]) (if (symbol? e) text (let ([r (temp)]) (line depth r " = " text) r))))]
            [xs (each (caddr x))] [ys (each (cadddr x))] [i (temp)] [ps (cadr (cadr x))]
            [ts (list (elem (type-of (caddr x) locals)) (elem (type-of (cadddr x) locals)))]
            [names (map (lambda (p t) (own-name p t locals)) ps ts)])
       (line depth "for " i " in 0.." xs ".len {")
       (line (+ depth 1) (snake (car names)) " = " xs "[" i "]")
       (line (+ depth 1) (snake (cadr names)) " = " ys "[" i "]")
       (effect (+ depth 1) (subst (caddr (cadr x)) (map cons ps names)) (append (map cons names ts) locals))
       (line depth "}"))]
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
    ;; a value that nothing takes: what a function gives where it was called for what it does
    [(and sona-ways? (or (boolean? x) (number? x) (string? x))) (void)]
    [(not (pair? x)) (untranslated depth x)]
    [(and (lib-call? x 'system-bars!) (= 3 (length x)))
     (line depth "system_bars(" (value (cadr x) locals depth) ", " (value (caddr x) locals depth) ")")]
    [(and (word-of (car x)) (not (string=? (cadddr (word-of (car x))) ""))) (line depth (value x locals depth))]
    ;; (window/paint! id color (fn [] ...))
    [(and (lib-head? x 'window/paint!) (= 4 (length x)) (integer? (caddr x)) (thunk? (cadddr x)))
     (line depth "paint_window(" (value (cadr x) locals depth) ", 0x" (string-downcase (number->string (caddr x) 16)) ") callback {")
     (effect (+ depth 1) (caddr (cadddr x)) locals)
     (line depth "}")]
    [(and (eq? (car x) 'for-each) (lambda-of-one? (cadr x)))
     (let* ([old (car (cadr (cadr x)))] [name (unused-name old locals)] [t (elem (type-of (caddr x) locals))])
       (line depth "for " (snake name) " in " (value (caddr x) locals depth) " {")
       (effect (+ depth 1) (if (eq? name old) (caddr (cadr x)) (subst (caddr (cadr x)) (list (cons old name)))) (cons (cons name t) locals))
       (line depth "}"))]
    [(eq? (car x) 'set!)
     (line depth (var-name (cadr x) locals) " = "
       (cond [(and (eq? (hashtable-ref kinds (cadr x) #f) 'def) (not (assq (cadr x) locals))) (value-as (caddr x) (hashtable-ref types (cadr x) #f) locals depth)]
             [(and sona-ways? (assq (cadr x) locals)) (value-as (caddr x) (cdr (assq (cadr x) locals)) locals depth)]
             [else (value (caddr x) locals depth)]))]
    ;; the same with a time limit, for work that asks whether to stop
    [(and (lib-head? x 'perform) (= 4 (length x)) (number? (cadddr x)) (pair? (caddr x)) (eq? (car (caddr x)) 'lambda) (= 2 (length (cadr (caddr x))))
          (not (memq (car (cadr (caddr x))) (free (caddr (caddr x))))))
     (let* ([stop (cadr (cadr (caddr x)))] [locals (cons (cons stop "fn") locals)] [body (caddr (caddr x))] [t (type-of body locals)])
       (line depth "perform_for(" (value (cadr x) locals depth) ", " (float (cadddr x)) ") callback |" (snake stop) ": @keep fn| {")
       (result (+ depth 1) body locals (if (union? t) t (one-of (alternatives t))))
       (line depth "}"))]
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
    ;; work of any other shape: told when to stop, with a limit or none, in a lane or none, and
    ;; reporting on its way. A key that is a list, (cons 'covers paths), is its first word and the rest
    [(and (lib-head? x 'perform) (memv (length x) '(3 4 5)) (pair? (caddr x)) (eq? (car (caddr x)) 'lambda) (= 2 (length (cadr (caddr x)))))
     (let* ([ps (cadr (caddr x))] [report (own-name (if (made? (car ps)) 'report (car ps)) "report" locals)] [stop (own-name (if (made? (cadr ps)) 'stopped (cadr ps)) "fn" locals)]
            [body (subst (caddr (caddr x)) (list (cons (car ps) report) (cons (cadr ps) stop)))]
            [inner (cons* (cons report "report") (cons stop "fn") locals)] [t (type-of body inner)]
            [key (cond [(quoted? (cadr x)) (word (cadr x))]
                       [(and (pair? (cadr x)) (eq? (car (cadr x)) 'cons) (quoted? (cadr (cadr x))))
                        (string-append "\"" (symbol->string (cadr (cadr (cadr x)))) " ${datum_text(" (part (caddr (cadr x)) locals depth) ")}\"")]
                       [else (value (cadr x) locals depth)])]
            [secs (if (and (> (length x) 3) (cadddr x)) (value-as (cadddr x) "float" locals depth) "0.0")]
            [lane (if (and (= (length x) 5) (list-ref x 4)) (if (quoted? (list-ref x 4)) (word (list-ref x 4)) (value (list-ref x 4) locals depth)) "\"\"")])
       (line depth "perform_work(" key ", " secs ", " lane ") callback |" (snake report) ": @keep fn, " (snake stop) ": @keep fn| {")
       (in-closure (fluid-let ([giving #f]) (result (+ depth 1) body inner (if (union? t) t (one-of (alternatives t))))))
       (line depth "}"))]
    ;; an effect asked to do its work: ((async/perform ...) send!)
    [(and (pair? x) (= 2 (length x)) (lib-head? (car x) 'perform) (symbol? (cadr x))) (effect depth (car x) locals)]
    ;; what work says of itself on its way
    [(and (pair? x) (symbol? (car x)) (= 2 (length x)) (equal? (cond [(assq (car x) locals) => cdr] [else #f]) "report"))
     (line depth (snake (car x)) "(" (part (cadr x) locals depth) ")")]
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
    [(and (pair? x) (symbol? (car x)) (eq? (hashtable-ref kinds (car x) #f) 'fn)) (line depth (value x locals depth))]
    [(and (pair? x) (member (car x) '((lib after) (lib every))) (quoted? (cadr x)))
     (line depth (cadr (car x)) "_timer(" (word (cadr x)) ", " (value-as (caddr x) "float" locals depth) ")")]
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
;; The loops around the one being written, each with what it goes round by: a
;; loop in the last place of another may send that one round again
(define outer-loops '())
(define (loop-lines depth x locals t)
  (let*-values ([(locals body) (bind (list 'let (map (lambda (b t) (if (string=? t (type-of (cadr b) locals)) b (list (car b) (list 'typed t (cadr b))))) (caddr x) (loop-types x locals)) (cadddr x)) locals depth)])
    (let* ([name (cadr x)] [vars (map car (list-head locals (length (caddr x))))] [vars (reverse vars)])
      (define (again? x) (and (pair? x) (eq? (car x) name)))
      (define (outer? x) (and (pair? x) (symbol? (car x)) (assq (car x) outer-loops) #t))
      (define (round? x) (and (pair? x) (not (eq? (car x) 'quote)) (or (again? x) (outer? x) (exists round? x))))
      (define (leave depth x locals)
        (if t (begin (result depth x locals t) (when (and giving (not (eq? giving 'row))) (line depth "break")))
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
             (for-each (lambda (e text) (line depth (snake (car e)) " = " (or text (let ([t (cdr (assq (car e) locals))]) (if (string=? t "float") (value-as (cdr e) t locals depth) (value (cdr e) locals depth)))))) next texts))]
          ;; the loop around this one goes round: its own are given, and this one is left
          [(outer? x)
           (for-each (lambda (v a) (unless (eq? v a) (line depth (snake v) " = " (value a locals depth)))) (cdr (assq (car x) outer-loops)) (cdr x))
           (line depth "break")]
          ;; a loop in here that may send this one round
          [(and (loop? x) (let mentions ([b (cadddr x)]) (and (pair? b) (not (eq? (car b) 'quote)) (or (eq? (car b) name) (exists mentions b)))))
           (fluid-let ([outer-loops (cons (cons name vars) outer-loops)]) (loop-lines depth x locals t))]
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
(define (catches? x) (and (pair? x) (not (eq? (car x) 'quote)) (or (eq? (car x) '$guard) (exists catches? (if (list? x) x '())))))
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
    [(raises? x) (effect depth x locals)]
    ;; his effects are done when update has given the model: what it is, and
    ;; which of them are wanted, is worked out before any is
    [(and (pair? x) (equal? (car x) '(lib with-effects))
          (exists (lambda (e) (and (pair? e) (or (eq? (car e) 'lambda) (and (eq? (car e) 'if) (pair? (caddr e)) (eq? (car (caddr e)) 'lambda))))) (cddr x)))
     (let* ([named (lambda (text) (if (for-all (lambda (c) (or (char-alphabetic? c) (char-numeric? c) (char=? c #\_))) (string->list text)) text
                                      (let ([r (temp)]) (line depth r " = " text) r)))]
            [model (named (value-as (cadr x) t locals depth))]
            [tests (let each ([es (cddr x)]) (if (null? es) '() (let ([test (and (pair? (car es)) (eq? (car (car es)) 'if) (named (truth (cadr (car es)) locals depth)))]) (cons test (each (cdr es))))))])
       (for-each
         (lambda (e test)
           (if (not test) (effect depth e locals)
               (begin (line depth "if " test " {") (effect (+ depth 1) (caddr e) locals) (line depth "}"))))
         (cddr x) tests)
       (line depth "return " model))]
    [(and (pair? x) (equal? (car x) '(lib with-effects)))
     (let ([model (value-as (cadr x) t locals depth)])
       (for-each (lambda (e) (effect depth e locals)) (cddr x))
       (line depth "return " model))]
    [(and (pair? x) (eq? (car x) 'let) (or (effects? x) (loops? x)))
     (let-values ([(locals body) (bind x locals depth)]) (result depth body locals t))]
    ;; (database/transaction db (fn [] (work ...))): all of it, or none of it
    [(and (lib-head? x 'db/transaction) (= 3 (length x)) (thunk? (caddr x)) (not giving))
     (let ([db (value (cadr x) locals depth)] [r (temp)])
       (line depth "moi_database.begin(" db ")")
       (line depth "try {")
       (line (+ depth 1) r " = " (value (caddr (caddr x)) locals (+ depth 1)))
       (line (+ depth 1) "moi_database.commit(" db ")")
       (line (+ depth 1) "return " r)
       (line depth "} catch why {")
       (line (+ depth 1) "moi_database.rollback(" db ")")
       (line (+ depth 1) "panic(why)")
       (line depth "}"))]
    [(and giving (loops? x)) (untranslated depth x)]
    [(loop? x) (loop-lines depth x locals t)]
    ;; (guard (e [else ...]) ...): whatever is raised in there
    [(and (pair? x) (eq? (car x) '$guard) (null? (cdr (cadr (caddr x)))) (not (memq (car (cadr (caddr x))) (free (caddr (caddr x))))))
     (line depth "try {")
     (result (+ depth 1) (caddr (cadddr x)) locals t)
     (line depth "} catch why {")
     (result (+ depth 1) (caddr (caddr x)) locals t)
     (line depth "}")]
    ;; (or a b), where a may be nothing and b does something
    [(and (pair? x) (eq? (car x) 'or-else) (may-be-nothing (cadr x) locals) (heavy? (caddr x)) (not giving))
     (let* ([own (string-append (bare t) "?")] [a (if (optional? (cadr x) locals) (raw (cadr x) locals depth) (value (cadr x) locals depth))] [r (temp)])
       (line depth r " = " a)
       (line depth "if " r " != none { return " r (if (ends? t "?") "" "!") " }")
       (result depth (caddr x) locals t))]
    ;; (guard (c [(csv/csv-error? c) ...]) ...): a package's error is a panic
    ;; whose reason it can take apart; any other goes on
    [(and (pair? x) (eq? (car x) '$guard))
     (let* ([handler (caddr x)] [c (car (cadr handler))] [raise (cadr (cadr handler))] [clause (caddr handler)] [locals* (guard-locals x locals)])
       (if (not (and (pair? clause) (eq? (car clause) 'if) (lib-head? (cadr clause) 'csv/csv-error?) (equal? (cadddr clause) (list raise))))
           (untranslated depth x)
           (begin
             (line depth "try {")
             (result (+ depth 1) (caddr (cadddr x)) locals t)
             (line depth "} catch why {")
             (line (+ depth 1) (snake c) " = moi_csv.error_of(why)")
             (line (+ depth 1) "if " (snake c) " == none { panic(why) }")
             (result (+ depth 1) (caddr clause) locals* t)
             (line depth "}"))))]
    [(and (pair? x) (eq? (car x) 'let) (or (steps? (caddr x)) giving (union? t) (ends? t "?")))
     (let-values ([(locals body) (bind x locals depth)]) (result depth body locals t))]
    [(and (pair? x) (eq? (car x) 'if) (= 4 (length x)) (not (loops? x)) (not (effects? x))
          (or giving (exists raises? (cddr x)) (catches? x) (union? t) (steps? (caddr x)) (steps? (cadddr x)) (and (ends? t "?") (eq? (cadddr x) #f) (not (may-be-nothing (caddr x) locals)))))
     (line depth "if " (truth (cadr x) locals depth) " {")
     (result (+ depth 1) (caddr x) (narrowed (cadr x) #t locals) t)
     (if (and giving (not (eq? giving 'row)))
         (unless (eq? (cadddr x) #f) (line depth "} else {") (result (+ depth 1) (cadddr x) (narrowed (cadr x) #f locals) t) (line depth "}"))
         (begin (line depth "}") (result depth (cadddr x) (narrowed (cadr x) #f locals) t)))
     (when (and giving (not (eq? giving 'row)) (eq? (cadddr x) #f)) (line depth "}"))]
    [(and (pair? x) (eq? (car x) 'or-else) (string=? t "bool") (loops? (caddr x)))
     (line depth "if " (truth (cadr x) locals depth) " { return true }")
     (result depth (caddr x) locals t)]
    [(and (pair? x) (eq? (car x) 'if) (= 4 (length x)) (or (effects? x) (loops? x)))
     (let ([test (truth (cadr x) locals depth)])
       ;; a test that is itself one thing or another is worked out before
       (line depth "if " (if (starts? test "if ") (let ([r (temp)]) (line depth r " = " test) r) test) " {"))
     (result (+ depth 1) (caddr x) locals t)
     (line depth "}")
     (result depth (cadddr x) locals t)]
    [(and (not giving) (ends? t "[]") (pair? x) (eq? (car x) 'quote) (or (vector? (cadr x)) (pair? (cadr x))) (not (catalog? (cadr x))) (not (string=? t "Datum[]")) (not (string=? t "FieldError[]")))
     (let ([r (temp)])
       (line depth r " = make([]" (written (elem t)) ", 0)")
       (for-each (lambda (a) (line depth r ".push(" (value-as a (elem t) locals depth) ")")) (if (vector? (cadr x)) (vector->list (cadr x)) (cadr x)))
       (line depth "return " r))]
    [(eq? giving 'row)
     (unless (eq? x #f) (line depth row-name " = " (value-as x (bare t) locals depth)))
     (line depth "return " row-name)]
    [giving (line depth giving " = " (value-as x t locals depth))]
    [else (line depth "return " (value-as x t locals depth))]))

;; ---- top-level forms ----

(define (params-text params ts)
  (join (filter values (map (lambda (p t) (and (not (string=? t "tree")) (string-append (snake p) ": " (if (member t '("fn" "byte[]")) (string-append "@keep " t) (written t))))) params ts)) ", "))
(define (arrow xs) (cdr (memq '=> xs)))
;; An arm's pattern: a name is bound, _ is anything, :save is that symbol
(define (keyword? p) (and (symbol? p) (char=? #\: (string-ref (symbol->string p) 0))))
(define (binder? p) (and (symbol? p) (not (eq? p '_)) (not (keyword? p))))
(define (arm-guard arm) (let ([rest (cddr arm)]) (and (eq? (car rest) 'when) (cadr rest))))
;; What each part of a pattern is given: (name . type) for a name, for
;; :save the symbol, #f for _, and for (list a b) the same of each of a list
(define (keyword-text p) (let ([s (symbol->string p)]) (substring s 1 (string-length s))))
(define (list-pattern? p) (and (pair? p) (eq? (car p) 'list) (for-all symbol? (cdr p)) (not (memq '& (cdr p)))))
;; (list :covers & _): a key that is a list, of which only what it starts with is asked
(define (key-pattern? p) (and (pair? p) (eq? (car p) 'list) (pair? (cdr p)) (keyword? (cadr p)) (memq '& (cdr p)) #t))
;; The types of what the message an arm is for carries. What work sends is
;; (worker key done value), and the value is as that work's.
(define (arm-types arm)
  (let ([tag (car (cadr arm))] [pattern (cdr (cadr arm))])
    (if (eq? tag 'worker)
        (and (= 3 (length pattern))
             (let ([t (work-type (if (key-pattern? (car pattern)) (cadr (car pattern)) (car pattern)))])
               (and t (list "string" "string" (cond [(eq? ':done (cadr pattern)) t]
                                                    ;; whatever it says of itself: what it gives, or nothing
                                                    [(not (keyword? (cadr pattern))) (if (member "false" (alternatives t)) t (either (append (alternatives t) '("false"))))]
                                                    [else (one-of '("false"))])))))
        (hashtable-ref tags tag '()))))
;; What work gives, by its key: that of the key, and of any whose key is told
;; only as the app runs. An arm for any key may have what any of them gives.
(define (work-type key)
  (let* ([all (lambda (ks) (filter values (map (lambda (k) (hashtable-ref results k #f)) ks)))]
         [ts (all (if (keyword? key) (list (string->symbol (keyword-text key)) 'any) (vector->list (hashtable-keys results))))])
    (cond [(null? ts) #f] [(null? (cdr ts)) (car ts)] [else (either (apply append (map alternatives ts)))])))
;; The types of what a (list a b) of an arm is of
(define (list-types p t)
  (let ([n (length (cdr p))])
    (cond [(ends? t "[]") (map (lambda (p) (elem t)) (cdr p))]
          [(and (union? t) (find (lambda (t) (and (tuple? t) (= n (length (tuple-types t))))) (alternatives t))) => tuple-types]
          [else #f])))
(define (carried? pattern ts)
  ;; an arm that takes nothing of its message asks nothing of what it carries
  (or (null? pattern)
      (and ts (= (length pattern) (length ts))
           (for-all (lambda (p t) (cond [(key-pattern? p) #t] [(symbol? p) (or (eq? p '_) (part-read "" t))]
                                        [(list-pattern? p) (let ([ts (list-types p t)]) (and ts (for-all (lambda (t) (part-read "" t)) ts)))] [else #f])) pattern ts)
           #t)))
(define (arm-locals arm)
  (if (and (eq? (car arm) 'on) (pair? (cdr (cadr arm))) (carried? (cdr (cadr arm)) (arm-types arm)))
      (apply append
        (map (lambda (p t)
               (cond [(list-pattern? p) (filter (lambda (e) (binder? (car e))) (map cons (cdr p) (list-types p t)))]
                     [(binder? p) (list (cons p t))]
                     [else '()]))
             (cdr (cadr arm)) (arm-types arm)))
      '()))
(define (pattern-names arm)
  (filter binder? (apply append (map (lambda (p) (cond [(key-pattern? p) '()] [(list-pattern? p) (cdr p)] [else (list p)])) (cdr (cadr arm))))))
(define (emit-form x)
  (define head (and (pair? x) (car x)))
  (define name (let ([n (and (pair? x) (pair? (cdr x)) (cadr x))]) (cond [(assq n renamed) => cdr] [else n])))
  ;; those that were inside it come first
  (when (symbol? name) (for-each (lambda (own) (emit-form (list (if (eq? (hashtable-ref kinds own #f) 'view) 'defview 'defn) own))) (hashtable-ref lifted name '())))
  (when (symbol? name) (set! at-work name))
  (set! temps 0)
  (set! bound '())
  (set! avoid (if (and (symbol? name) (memq head '(defn defview defmemo))) (words-called (hashtable-ref bodies name #f)) '()))
  (when (and sona-ways? (symbol? name) (memq head '(defn defview defmemo)) (hashtable-ref params-of name #f)
             (exists (lambda (p) (member (snake p) avoid)) (hashtable-ref params-of name #f)))
    (let* ([ps (hashtable-ref params-of name #f)]
           [renames (filter values (map (lambda (p) (and (member (snake p) avoid) (cons p (string->symbol (format "~a-given" p))))) ps))])
      (hashtable-set! params-of name (map (lambda (p) (cond [(assq p renames) => cdr] [else p])) ps))
      (hashtable-set! bodies name (subst (hashtable-ref bodies name #f) renames))))
  (when (and (symbol? name) (memq head '(defn defview defmemo)) (types-given name))
    (set! bound (map cons (hashtable-ref params-of name #f) (types-given name))))
  (case (if (and (symbol? name) (assq name hand)) 'by-hand head)
    [(by-hand) (line 0 "// " name " is written by hand: " hand-file ".") (newline out)]
    [(import view/run view/run-viewport view/run-sized defstruct suppress-greeting) (void)]
    [(defsignal)
     (line 0 "var app_" (snake name) " = " (value (caddr x) '() 0)) (newline out)]
    [(defcomputed)
     (line 0 (snake name) "() -> " (hashtable-ref types name #f) " { return " (value (hashtable-ref bodies name #f) '() 0) " }") (newline out)]
    ;; a value the app names: a var, given its value as the app starts
    [(def)
     (if (eq? (hashtable-ref kinds name #f) 'fn) (emit-form (list 'defn name))
     (if (hashtable-ref aliases name #f) (begin (line 0 "// " name " is another name for one of moi's own.") (newline out))
     (let ([t (hashtable-ref types name #f)])
       (line 0 "var app_" (snake name) ": " (written t) (if (record-var? name '()) "? = none" (string-append " = " (zero t))))
       (line 0 (snake name) "_value() -> " (written t) " {")
       (result 1 (hashtable-ref bodies name #f) '() t)
       (line 0 "}") (newline out))))]
    [(defn defview defmemo)
     (let ([params (hashtable-ref params-of name #f)] [ts (types-given name)] [body (hashtable-ref bodies name #f)])
       (cond
         [(eq? (hashtable-ref kinds name #f) 'inline)
          (line 0 "// " name " takes a function: it is written out where it is called.") (newline out)]
         [(eq? (hashtable-ref kinds name #f) 'sender)
          (line 0 (fn-name name) "() {")
          (effect 1 body (list (cons (car params) "send")))
          (line 0 "}") (newline out)]
         [(not ts)
          (line 0 "// " name " is not called from the app's view or update: it is not here.") (newline out)]
         ;; (fn [send!] ...): what it does, when it is an effect
         [(eq? (hashtable-ref kinds name #f) 'command)
          (line 0 (fn-name name) "(" (params-text params ts) ") {")
          (effect 1 (caddr body) (cons (cons (car (cadr body)) "command") (map cons params ts)))
          (line 0 "}") (newline out)]
         [(eq? head 'defn)
          (let* ([locals (map cons params ts)] [t (type-of (cons name params) locals)] [in? (needs-scope? name)]
                 [taken (params-text (append params (if in? '(scope) '())) (append ts (if in? '("Scope") '())))])
            (line 0 (fn-name name) "(" taken ") " (if (string=? t "void") "" (string-append "-> " (written t) " ")) "{")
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
          (line 0 (fn-name name) "(" (params-text params ts) ") {")
          (element 1 body (map cons params ts))
          (line 0 "}") (newline out)]))]
    [(defevent)
     (let* ([state (car (caddr x))] [event (cadr (caddr x))]
            [ts (or (hashtable-ref param-types name #f) (fail name " is never called"))]
            [st (event-type name)] [locals (map cons (list state event) ts)])
       (line 0 (fn-name name) "(" (if (eq? state '_) "_unused" (snake state)) ": " (car ts) ", " (snake event) ": Msg) -> " st " {")
       (for-each
         (lambda (arm prepared)
           (let ([guard (car prepared)] [body (cdr prepared)])
             (cond
               [(eq? (car arm) 'on)
                (let* ([tag (car (cadr arm))] [pattern (cdr (cadr arm))] [ts (if (null? pattern) '() (or (arm-types arm) '()))]
                       [places (map (lambda (i) (string-append (snake event) ".parts[" (number->string i) "]")) (iota (length pattern)))]
                       ;; each part, those of a list among them: what is asked of it, where it is, its type
                       [parts (if (carried? pattern ts)
                                  (apply append
                                    (map (lambda (p t place)
                                           (cond
                                             [(key-pattern? p) (list (list (cadr p) (string-append "key_head(" place ".s)")))]
                                             [(list-pattern? p)
                                               (map (lambda (p i t) (list p (part-read (string-append place ".parts[" (number->string i) "]") t))) (cdr p) (iota (length (cdr p))) (list-types p t))]
                                             [else (list (list p (or (part-read place t) place)))]))
                                         pattern ts places))
                                  '())]
                       [names (map (lambda (p) (own-name (car p) (cdr p) locals)) (arm-locals arm))]
                       [renamed (map (lambda (p n) (cons (car p) n)) (arm-locals arm) names)]
                       [called (lambda (p) (cdr (assq p renamed)))]
                       [here (append (map (lambda (p n) (cons n (cdr p))) (arm-locals arm) names) locals)]
                       [guard (and guard (subst guard renamed))] [body (subst body renamed)])
                  (if (not (carried? pattern ts))
                      (untranslated 1 arm)
                      (begin
                        (line 1 "if " (snake event) ".tag == " (str (symbol->string tag))
                              ;; a message of more or less than the arm names is another's
                              (if (null? pattern) "" (string-append " && " (snake event) ".parts.len == " (number->string (length pattern))))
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
    [(->) (void)]   ; the app's last form, which runs it
    [else (unless (startup? x) (untranslated 0 x) (newline out))]))

;; What the app does as it starts, before its (view/run ...): a call of one
;; of moi's words, view/system-bars! or the like, that is no definition
(define startup '())
(define (startup? x)
  (and (pair? x) (symbol? (car x)) (not (memq (car x) '(view/run view/run-viewport view/run-sized)))
       (memv #\/ (string->list (symbol->string (car x)))) #t))
;; Each form is expanded, simplified and then given to moi itself, in the
;; order the app has them, so each sees the records and macros before it.
(define (prepare! x)
  (if (getenv "AETHER_SURVEY")
      ;; what can not be made ready yet, said for each form and gone on from
      (let ([why (call/cc (lambda (k)
                   (fluid-let ([soft (lambda (v) (k 'failed))])
                     (guard (c [else (k (call-with-string-output-port (lambda (p) (display-condition c p))))])
                       (prepare-form! x) #f))))])
        (when why
          (display (format "survey: ~s: ~a\n" (and (pair? x) (pair? (cdr x)) (list (car x) (cadr x))) why) (current-error-port))
          (guard (c [else (void)]) (eval `(define ,(cadr x) #f) env))))
      (prepare-form! x)))
(define (prepare-form! x)
  (if (and (pair? x) (pair? (cdr x)) (symbol? (cadr x)) (assq (cond [(assq (cadr x) renamed) => cdr] [else (cadr x)]) hand))
      (eval `(define ,(cadr x) #f) env)
      (prepare-ready! x)))
(define (prepare-ready! x)
  (define head (and (pair? x) (car x)))
  (define name (and (pair? x) (pair? (cdr x)) (cadr x)))
  (define (called-here n) (cond [(assq n renamed) => cdr] [else n]))
  (define (keep! kind params body)
    (define name (called-here (cadr x)))
    (when show-forms (pretty-print (list name kind params body) (current-error-port)))
    (hashtable-set! kinds name kind) (hashtable-set! params-of name params) (hashtable-set! bodies name body))
  (case head
    [(defstruct)
     (let ([fields (map (lambda (f)
                          (cond [(not (pair? f)) (cons f #f)]
                                [(eq? (cadr f) #f) (cons (car f) 'maybe)]
                                [(equal? (cadr f) '(quote ())) (cons (car f) 'nil)]
                                [else (cons (car f) (try (lambda () (type-of (expand-body '() (cadr f)) '()))))]))
                        (cddr x))])
       ;; what port.inc says of a field that its Scheme leaves to its values
       (for-each (lambda (f) (let ([said (assq (car f) (cond [(assq (capital name) declared-fields) => cdr] [else '()]))]) (when said (set-cdr! f (cadr said))))) fields)
       (for-each (lambda (f) (when (and (pair? f) (pair? (cadr f)) (eq? (car (cadr f)) 'quote) (symbol? (cadr (cadr f)))) (set! symbolic (cons (cons (capital name) (car f)) symbolic)))) (cddr x))
       (for-each (lambda (f) (when (and (pair? f) (pair? (cadr f)) (not (eq? (car (cadr f)) 'quote))) (set! computed-defaults (cons (cadr f) computed-defaults)))) (cddr x))
       (hashtable-set! records name (capital name))
       (hashtable-set! kinds (capital name) 'struct)
       (hashtable-set! structs (capital name) fields)
       (set! first-types (cons (cons fields (map cdr fields)) first-types))
       (for-each (lambda (f) (hashtable-set! accessors (string->symbol (format "~a-~a" name (car f))) (car f))) fields))]
    [(defsignal) (hashtable-set! kinds name 'signal) (hashtable-set! types name (type-of (caddr x) '()))]
    [(defcomputed) (keep! 'computed '() (expand-body '() (caddr x)))]
    [(def)
     (let ([body (expand-body '() (caddr x))])
       (cond [(and (pair? body) (eq? (car body) 'lib)) (hashtable-set! aliases (called-here name) body)]
             ;; (def notes book-items): another name for a record's field
             [(and (symbol? body) (hashtable-ref accessors body #f)) => (lambda (field) (keep! 'fn '(record) (list 'field 'record field)))]
             [else (keep! 'def '() body)]))]
    [(defn)
     (let* ([params (caddr x)] [body (fluid-let ([inside (called-here name)]) (expand-body params (cons 'begin (cdddr x))))]
            [calls? (let applied? ([b body])
                      (and (pair? b) (not (memq (car b) '(quote lib)))
                           (or (and (memq (car b) params) (pair? (cdr b)) #t)
                               (and (memq (car b) '(filter remp find exists for-all for-each map)) (pair? (cdr b)) (memq (cadr b) params) #t)
                               (and (list? b) (exists applied? b)))))])
       (keep! (cond [(equal? params '(send!)) 'sender]   ; an effect: it is given moi's send!
                    [calls? 'inline]
                    [(and (pair? body) (eq? (car body) 'lambda) (= 1 (length (cadr body)))) 'command]
                    ;; one that gives three values or more: they go to what asks for them
                    [(let tail ([b body]) (and (pair? b) (cond [(eq? (car b) 'let) (tail (caddr b))] [(eq? (car b) 'if) (and (= 4 (length b)) (tail (caddr b)))]
                                                                 [(eq? (car b) 'values) (> (length b) 3)] [else #f])))
                     'inline]
                    ;; one that gives a function, or only hands what it is given to a word of moi's
                    [(and (pair? body) (memq (car body) '(if let)) (made-function? body)) 'inline]
                    [(and (pair? body) (eq? (car body) 'lambda) (list? (cadr body)) (> (length (cadr body)) 1)) 'inline]
                    [(handed? params body) 'inline]
                    [(and (pair? body) (pair? (car body)) (eq? (caar body) 'lib) (pair? params) (equal? (cdr body) params)) 'inline]
                    ;; one that gives what makes a message of a value, (state/event-fn :change i)
                    [(and (lib-call? body 'event-fn) (pair? (cdr body)) (quoted? (cadr body))) 'inline]
                    [else 'fn])
              params body))]
    [(defview)
     (let ([body (fluid-let ([inside name]) (expand-view x))])
       (keep! (if (handed? (caddr x) body) 'inline 'view) (caddr x) body))]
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
                   (cdddr x))))]
    ;; (view/system-bars! #f #f) on a line of its own: done as the app starts
    [else (when (startup? x) (set! startup (append startup (list (expand-body '() x)))))])
  (unless (or (memq head '(view/run view/run-viewport view/run-sized)) (startup? x))
    ;; a view that calls the canvas or the host loads the libraries that do,
    ;; and they need moi's host, which this Chez is not in. Nothing here runs
    ;; a view: its name is all the forms after it want.
    (guard (c [(and (memq head '(defview defmemo defn defevent def)) (who-condition? c) (equal? (condition-who c) "foreign-procedure"))
               (eval `(define ,name #f) env)]
              ;; the app's last form, which runs it
              [(and (who-condition? c) (equal? (condition-who c) "foreign-procedure")) (void)])
      (when (getenv "AETHER_TRACE") (display "  eval\n" (current-error-port)))
      (eval `(moi-form ,x ()) env))))

;; The app's own libraries, from its imports: (open tasks/card) is
;; tasks/card.moi beside it
(define (library-files source imports)
  (define dir (path-parent source))
  (define (file-of spec)
    (let* ([s (symbol->string (if (pair? spec) (cadr spec) spec))]
           [s (let cut ([i 0]) (cond [(= i (string-length s)) s] [(char=? #\: (string-ref s i)) (substring s 0 i)] [else (cut (+ i 1))]))]
           [file (string-append (if (string=? dir "") "" (string-append dir "/")) s ".moi")])
      (and (file-exists? file) file)))
  ;; those a library imports itself come before it
  (let visit ([imports imports] [found '()])
    (fold-left
      (lambda (found spec)
        (let ([file (file-of spec)])
          (if (or (not file) (member file found)) found
              (append (visit (cdr (cadddr (car (read-moi file)))) found) (list file)))))
      found imports)))
;; The names a file's forms define
(define (defined forms)
  (map cadr (filter (lambda (x) (and (pair? x) (memq (car x) '(def defn defview defmemo defevent defsignal defcomputed)))) forms)))
;; What a file's names are called where a file after it, or the app itself,
;; has the same: a path of day/art's is art-path
(define (renames-of file others)
  (let ([taken (apply append others)] [prefix (path-root (path-last file))])
    (map (lambda (n) (cons n (string->symbol (format "~a-~a" prefix n))))
         (filter (lambda (n) (memq n taken)) (defined (cddddr (car (read-moi file))))))))

(define (git . args)
  (let-values ([(to from err pid) (open-process-ports (string-append "git " (join args " ")) 'line (native-transcoder))])
    (let ([s (get-line from)]) (if (eof-object? s) "" s))))
;; Where the app was taken from: moi's commit, and for each file the last
;; of his commits to change it, in the checkout this is run in.
(define (provenance files)
  (cons (string-append "From moi " (git "log -1 --format='%h (%cs)' HEAD") ":")
        (map (lambda (f) (string-append "  " f ", last changed in " (git "log -1 --format='%h (%cs)' HEAD --" f))) files)))

(define (zero t)
  (cond [(ends? t "[]") "[]"] [(ends? t "?") "none"]
        [(string=? t "int") "0"] [(string=? t "float") "0.0"] [(string=? t "string") "\"\""] [(string=? t "bool") "false"]
        [(string=? t "Theme") "\"\""]
        [(string=? t "long") "0"]
        [(hashtable-ref structs (string->symbol t) #f)
         => (lambda (fields) (string-append t " { " (join (map (lambda (f) (string-append (snake (car f)) ": " (zero (field-type (cdr f))))) fields) ", ") " }"))]
        [else (fail "a value of type " t " has no empty one yet")]))

;; What a thunk writes, after an import of each module it calls by name
(define (with-imports thunk)
  (let ([text (car (capture thunk))])
    (define (calls? what)
      (let ([n (string-length what)])
        (let find ([i 0]) (and (<= (+ i n) (string-length text)) (or (string=? (substring text i (+ i n)) what) (find (+ i 1)))))))
    (apply string-append
      (append (map (lambda (m) (if (calls? (string-append (car m) ".")) (string-append "import " (cdr m) "\n") ""))
                   '(("strbuilder" . "std.strbuilder") ("math" . "std.math") ("moi_forms" . "moi_forms") ("moi_sound" . "moi_sound") ("moi_csv" . "moi_csv") ("moi_datetime" . "moi_datetime") ("moi_pdf" . "moi_pdf") ("moi_swatches" . "moi_swatches")
                     ("moi_i18n" . "moi_i18n") ("moi_database" . "moi_database")
                     ("moi_playback" . "moi_playback") ("moi_mpv" . "moi_mpv") ("moi_metadata" . "moi_metadata") ("moi_settings" . "moi_settings") ("moi_icons" . "moi_icons")))
              (list text)))))
(define (translate dir)
  (let* ([config (read-all (string-append dir "/port.inc"))]
         ;; what is written by hand for the app, and the types that go with it, are said beside port.inc
         [config (if (file-exists? (string-append dir "/hand.inc")) (append (read-all (string-append dir "/hand.inc")) config) config)]
         [get (lambda (k) (cond [(assq k config) => cadr] [else (fail dir "/port.inc has no " k)]))]
         [source (get 'source)] [module (get 'module)]
         [forms (read-moi source)])
    (unless (and (pair? forms) (pair? (car forms)) (eq? (caar forms) 'import)) (fail source ": no import header"))
    (load-manifest!)
    (hashtable-set! tags 'timer '("string" "float"))   ; (timer key seconds)
    (for-each (lambda (tag) (hashtable-set! tags tag '("float" "float" "float" "float"))) '(drag drag-end))   ; what gestures is given
    (for-each (lambda (tag) (hashtable-set! tags tag '("float" "float"))) '(tap long-press))
    (hashtable-set! tags 'window '("int" "string" "int" "int"))   ; (window id kind a b)
    (for-each (lambda (tag) (hashtable-set! tags tag '("string"))) '(open-url open-file))   ; a link the app is opened by
    (for-each (lambda (pair) (hashtable-set! types (car pair) (cadr pair))) (cond [(assq 'types config) => cdr] [else '()]))
    (set! said-types (map car (cond [(assq 'types config) => cdr] [else '()])))
    (cond [(assq 'hand config) => (lambda (h) (set! hand-file (cadr h)) (set! hand (cddr h))
                                      (let ([path (string-append dir "/" hand-file)])
                                        (when (file-exists? path)
                                          (set! hand-lines (call-with-input-file path (lambda (p) (let loop ([acc '()]) (let ([l (get-line p)]) (if (eof-object? l) (reverse acc) (loop (cons l acc)))))))))))])
    (cond [(assq 'fields config) => (lambda (h) (set! declared-fields (cdr h)))])
    ;; what a message of the host's carries: (carries (drop "int" "string" "string?"))
    (cond [(assq 'carries config) => (lambda (h) (set! said-tags (map car (cdr h))) (for-each (lambda (e) (hashtable-set! tags (car e) (cdr e))) (cdr h)))])
    (cond [(assq 'params config) => (lambda (h) (set! said-params (cdr h)))])
    (set! sona-ways? (and (or (assq 'hand config) (assq 'fields config)) #t))
    ;; what work that is written by hand gives, by its key: (gives (catalog "Part:int|..."))
    (cond [(assq 'gives config) => (lambda (h) (set! said-results (map car (cdr h))) (for-each (lambda (e) (hashtable-set! results (car e) (cadr e))) (cdr h)))])
    (set! type-aliases (map (lambda (h) (cons (symbol->string (cadr h)) (caddr h))) (filter (lambda (h) (and (pair? h) (eq? (car h) 'alias))) config)))
    (cond [(assq 'opaque config) => (lambda (h) (set! opaque-types (map (lambda (e) (cons (symbol->string (car e)) (cdr e))) (cdr h))))])
    (let* ([files (library-files source (cdar forms))]
           [_ (set! own-errors (errors-in (cons forms (map read-moi files))))]
           [_ (set! themed-gaps? (own-gaps? (cons forms (map read-moi files))))]
           ;; a library's forms: (library name (export ...) (import ...) form ...)
           [forms-of (lambda (file) (cddddr (car (read-moi file))))]
           [renames (let each ([files files])
                      (if (null? files) '()
                          (cons (renames-of (car files) (cons (defined (cdr forms)) (map (lambda (f) (defined (forms-of f))) (cdr files)))) (each (cdr files)))))]
           ;; each library's forms, and what its names are called here
           [libraries (let each ([files files] [renames renames])   ; in turn, which map does not promise
                        (if (null? files) '()
                            (let ([lib (car (read-moi (car files)))])
                              (make-env! (car files) (cdr (cadddr lib)))
                              (set! renamed (car renames))
                              (for-each prepare! (cddddr lib))
                              ;; its records' defaults, which a library after it may leave to them
                              (guard (c [else (void)]) (invoke-library (cadr lib)))
                              (name-places! (cadr lib) #f)
                              (set! renamed '())
                              (let ([forms (cons (car renames) (cddddr lib))])
                                (cons forms (each (cdr files) (cdr renames)))))))]
           [run (or (find (lambda (x) (and (pair? x) (memq (car x) '(view/run view/run-viewport view/run-sized)))) forms)
                    ;; (-> (deck-new) run-sona), where a library's (defn run-sona [initial] ...
                    ;; (view/run-viewport initial update view)) runs it: that, of what it is given
                    (exists (lambda (lib)
                              (exists (lambda (f)
                                        (and (pair? f) (eq? (car f) 'defn) (= 1 (length (caddr f)))
                                             (let ([last (car (last-pair f))])
                                               (and (pair? last) (memq (car last) '(view/run view/run-viewport view/run-sized)) (eq? (cadr last) (car (caddr f)))
                                                    (exists (lambda (x)
                                                              (cond [(and (list? x) (= 3 (length x)) (eq? (car x) '->) (eq? (caddr x) (cadr f))) (cons (car last) (cons (cadr x) (cddr last)))]
                                                                    [(and (list? x) (= 2 (length x)) (eq? (car x) (cadr f))) (cons (car last) (cons (cadr x) (cddr last)))]
                                                                    [else #f]))
                                                            (cdr forms))))))
                                      (cdr lib)))
                            libraries)
                    (fail "no (view/run ...), (view/run-viewport ...) or (view/run-sized ...)"))]
           [path (string-append dir "/" module ".ae")])
      (make-env! source (cdar forms))
      ;; a record's defaults are in its library, once it has run
      (for-each (lambda (file)
                  (guard (c [(and (who-condition? c) (equal? (condition-who c) "foreign-procedure")) (void)])
                    (invoke-library (cadr (car (read-moi file)))))) files)
      (for-each prepare! (cdr forms))
      ;; a function that is written out where it is called, called by one before it in the app: now
      (let ([late? (lambda (b) (let look ([b b]) (and (pair? b) (not (memq (car b) '(quote lib)))
                                                      (or (and (symbol? (car b)) (eq? (hashtable-ref kinds (car b) #f) 'inline))
                                                          (and (list? b) (exists look b))))))])
        (vector-for-each
          (lambda (name)
            (let ([body (hashtable-ref bodies name #f)])
              (when (and (memq (hashtable-ref kinds name #f) '(fn view inline)) (late? body))
                (hashtable-set! bodies name (fluid-let ([inside name] [around (hashtable-ref params-of name '())]) (simplify body))))))
          (hashtable-keys kinds)))
      ;; of the words the app calls, moi's and Scheme's, those this file never names
      (when (getenv "AETHER_SURVEY")
        (let ([text (call-with-input-file "tools/aether.ss" get-string-all)] [seen (make-hashtable equal-hash equal?)])
          (define (names? n)
            (let* ([w (symbol->string n)] [k (string-length w)])
              (let find ([i 0]) (and (<= (+ i k) (string-length text))
                                     (or (and (string=? (substring text i (+ i k)) w)
                                              (or (= i 0) (memv (string-ref text (- i 1)) (string->list " ('\"[")))
                                              (or (= (+ i k) (string-length text)) (memv (string-ref text (+ i k)) (string->list " )]\""))))
                                         (find (+ i 1)))))))
          (define (walk x)
            (cond [(not (pair? x)) (void)]
                  [(eq? (car x) 'quote) (void)]
                  [(and (eq? (car x) 'lib) (pair? (cdr x)) (symbol? (cadr x)) (null? (cddr x))) (hashtable-update! seen (list 'moi (cadr x)) (lambda (n) (+ n 1)) 0)]
                  [else (when (and (symbol? (car x)) (list? x) (not (hashtable-ref kinds (car x) #f)) (not (hashtable-ref accessors (car x) #f)) (not (hashtable-ref structs (car x) #f)))
                          (hashtable-update! seen (list 'scheme (car x)) (lambda (n) (+ n 1)) 0))
                        (let each ([x x]) (when (pair? x) (walk (car x)) (each (cdr x))))]))
          (vector-for-each (lambda (b) (walk b)) (hashtable-values bodies))
          (vector-for-each (lambda (k) (unless (names? (cadr k)) (display (format "survey: unknown ~a word ~a, ~a times\n" (car k) (cadr k) (hashtable-ref seen k 0)) (current-error-port))))
                           (vector-sort (lambda (a b) (string<? (format "~a" a) (format "~a" b))) (hashtable-keys seen)))))
      ;; the model's type is its first value's; the view is given the model,
      ;; and update the model and a message
      ;; a value the app names may be made of another: those that can be told first
      (let again ([left (filter (lambda (name) (eq? (hashtable-ref kinds name #f) 'def)) (vector->list (hashtable-keys kinds)))] [n 0])
        (let ([later (filter (lambda (name)
                               (not (try (lambda ()
                                           (discover (hashtable-ref bodies name #f) '())
                                           (unless (memq name said-types) (hashtable-set! types name (type-of (hashtable-ref bodies name #f) '())))
                                           #t))))
                             left)])
          (cond [(null? later) (void)]
                [(and (< (length later) (length left)) (< n 50)) (again later (+ n 1))]
                [else (discover (hashtable-ref bodies (car later) #f) '()) (type-of (hashtable-ref bodies (car later) #f) '())])))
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
        (for-each (lambda (name) (when (eq? (hashtable-ref kinds name #f) 'sender) (discover (hashtable-ref bodies name #f) '((send! . "send"))))) (vector->list (hashtable-keys kinds)))
        (try (lambda () (look model)))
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
          (note-several!)
          ;; a record's field that starts as #f is told what else it holds by
          ;; update, before the view is asked what it hands on of it
          (try again)
          (hashtable-clear! param-types)
          (for-each (lambda (f) (hashtable-delete! types f)) told)
          (set! told '())
          (set! strict #t)
          ;; and again until a call tells nothing more of what it calls
          (let more ([n 0])
            (set! changed? #f)
            (set! gone-into '())
            (for-each (lambda (name) (when (eq? (hashtable-ref kinds name #f) 'def) (discover (hashtable-ref bodies name #f) '()))) (vector->list (hashtable-keys kinds)))
            ;; what an effect sends says what its message carries
            (for-each (lambda (name) (when (eq? (hashtable-ref kinds name #f) 'sender) (discover (hashtable-ref bodies name #f) '((send! . "send"))))) (vector->list (hashtable-keys kinds)))
            (discover initial '())
            (look model)
            (again)
            (when (and changed? (< n 20)) (more (+ n 1))))
          (settle-params!))
        ;; a computed value's type is its expression's, once the signals are known
        (for-each (lambda (name) (when (eq? (hashtable-ref kinds name #f) 'computed)
                                   (hashtable-set! types name (type-of (hashtable-ref bodies name #f) '()))))
                  (vector->list (hashtable-keys kinds)))
        (set! out (open-file-output-port path (file-options no-fail) 'block (native-transcoder)))
        (line 0 "// " source ", in Aether with aether-ui.")
        (line 0 "// Generated by tools/aether.ss from moi, then the fixups.")
        (line 0 "// Do not edit: change the translator, port.inc or fixups.patch, and run")
        (line 0 "// port.sh again.")
        (for-each (lambda (l) (line 0 "// " l)) (provenance (cons source files)))
        (line 0 "//")
        (line 0 "// Copyright (c) 2026 Mohammadreza Hajianpour.")
        (line 0 "// MIT, as moi is: see LICENSE at the root of this tree.")
        (newline out)
        (for-each (lambda (l) (when (starts? l "import ") (line 0 l))) hand-lines)
        (line 0 "import moi_ui (*)")
        (line 0 "import moi_theme (space, type_size, radius)")
        (line 0 "import std.os (os_getenv)")
        (display (with-imports (lambda ()
        (newline out)
        (let-values ([(names fields) (hashtable-entries structs)])
          (vector-for-each
            (lambda (name fields)
              (line 0 "struct " name " { "
                    (join (map (lambda (f) (string-append (snake (car f)) ": " (written (field-type (or (cdr f) (fail "no type for " name "'s " (car f) ": say it in port.inc")))))) fields) ", ")
                    " }")
              (newline out))
            names fields))
        (let* ([literal (or (number? initial) (string? initial) (boolean? initial) (quoted? initial))]
               [record (and (hashtable-ref structs (string->symbol model) #f) #t)]
               [held (if record "app_model!" "app_model")]
               [begun (apply append
                        (map (lambda (part)
                               (filter (lambda (n) (and (not (hashtable-ref aliases n #f)) (eq? (hashtable-ref kinds n #f) 'def)))
                                 (map (lambda (form) (cond [(assq (cadr form) (car part)) => cdr] [else (cadr form)])) (filter (lambda (form) (and (pair? form) (eq? (car form) 'def))) (cdr part)))))
                             (append libraries (list (cons '() (cdr forms))))))]
               [begins (or (pair? begun) (not literal))])
          ;; a module var starts as a constant, and a record's start is
          ;; worked out as the app starts: it is an optional that main fills
          (line 0 "var app_model: " model (if record "?" "") " = " (cond [record "none"] [(and literal initial) (value initial '() 0)] [else (zero model)]))
          (newline out)
          (for-each (lambda (lib) (set! renamed (car lib)) (for-each emit-form (cdr lib)) (set! renamed '())) libraries)
          (for-each emit-form (cdr forms))
          (same-lines!)
          (travel-lines!)
          (when hand-file
            (line 0 "// ---- written by hand: " dir "/" hand-file " ----")
            (newline out)
            (for-each (lambda (l) (unless (starts? l "import ") (line 0 l))) hand-lines)
            (newline out))
          ;; what the app works out as it starts, apart so that a test can have it too
          (when begins
            (line 0 "app_begin() {")
            (for-each (lambda (name) (line 1 "app_" (snake name) " = " (snake name) "_value()")) begun)
            (unless literal (line 1 "app_model = " (value initial '() 1)))
            (line 0 "}")
            (newline out))
          (line 0 "main() {")
          ;; what moi.json says the app's version is, for an app that asks
          (let ([project (string-append (path-parent source) "/moi.json")])
            (when (and (file-exists? project) (contains? (apply string-append (map (lambda (f) (call-with-input-file f get-string-all)) (cons source files))) "app-version"))
              (let* ([text (call-with-input-file project get-string-all)] [what "\"version\": \""] [n (string-length what)]
                     [at (let find ([i 0]) (cond [(> (+ i n) (string-length text)) #f] [(string=? (substring text i (+ i n)) what) (+ i n)] [else (find (+ i 1))]))])
                (when at (line 1 "version(" (str (substring text at (let end ([j at]) (if (char=? (string-ref text j) #\") j (end (+ j 1)))))) ")")))))
          ;; the scheme of the links that open the app, where moi.json names one
          (let ([project (string-append (path-parent source) "/moi.json")])
            (when (file-exists? project)
              (let* ([text (call-with-input-file project get-string-all)] [what "\"linkScheme\": \""] [n (string-length what)]
                     [at (let find ([i 0]) (cond [(> (+ i n) (string-length text)) #f] [(string=? (substring text i (+ i n)) what) (+ i n)] [else (find (+ i 1))]))])
                (when at (line 1 "link_scheme(" (str (substring text at (let end ([j at]) (if (char=? (string-ref text j) #\") j (end (+ j 1)))))) ")")))))
          (when begins (line 1 "app_begin()"))
          (for-each (lambda (x) (effect 1 x '())) startup)
          (line 1 "on_view() callback { " (fn-name view) "(" held (case (length boxes) [(0) ""] [(1) ", safe_box()"] [else ", screen_box(), safe_box()"]) ") }")
          (line 1 "on_message() callback |event: Msg| { app_model = " (fn-name update) "(" held ", event) }")
          ;; where the app's own files are, if it has any
          (cond [(file-exists? (string-append (path-parent source) "/assets")) (line 1 "assets(" (str (string-append (path-parent source) "/assets")) ")")]
                ;; an app with none of its own, that draws a picture, has moi's: assets/moi.png
                [(and (file-exists? "assets") (contains? (call-with-input-file source get-string-all) "canvas/image")) (line 1 "assets(\"assets\")")])
          ;; under the check a player and a reader of tags are stood in for, as on moi's side
          (when (member '(moi-mpv) used-libraries)
            (line 1 "if checking() {")
            (line 2 "moi_mpv.stand_in(|said: string| { check_note(said) })")
            (line 2 "on_clock(|gone: float| { moi_mpv.stand_in_time(gone) })")
            (line 1 "}"))
          (when (member '(moi-metadata) used-libraries) (line 1 "if checking() { moi_metadata.stand_in() }"))
          (line 1 "taps = os_getenv(\"MOI_DUMP\")")
          (if (member '(moi-sound) used-libraries)
              (begin
                ;; what is played is mixed but not heard, and is among what is compared
                (line 1 "if taps != null {")
                (line 2 "moi_sound.silent()")
                (line 2 "dump(360, 640, taps)")
                (line 2 "print(moi_sound.done())")
                (line 1 "} else { run(" (str (get 'title)) ") }"))
              (line 1 "if taps != null { dump(360, 640, taps) } else { run(" (str (get 'title)) ") }"))
          (line 0 "}")))) out)
        (close-port out)
        (display (string-append "aether: wrote " path "\n"))))))

;; ---- the theme, read out of moi ----

(define (theme!)
  (let ([e (copy-environment (scheme-environment))])
    (eval '(import (prefix (moi theme) t:)) e)
    (let ([night (eval 't:night e)] [day (eval 't:day e)] [contrast (eval 't:high-contrast e)]
          [path "ports/aether/moi_theme.ae"])
      (define (value-in theme group key) (eval `(,group ',theme ',key) e))
      ;; Day is Night in other colours. Should he change that, the rest of a
      ;; theme must be asked for by theme too.
      (define (value group key)
        (let ([v (value-in night group key)])
          (unless (equal? v (value-in day group key)) (fail "Day's " key " is not Night's"))
          v))
      (set! out (open-file-output-port path (file-options no-fail) 'block (native-transcoder)))
      (line 0 "// moi's Night, Day and High contrast themes (scheme/moi/theme.sls), their values read out of moi.")
      (line 0 "// Generated by tools/aether.ss --theme. Do not edit.")
      (line 0 "//")
      (line 0 "// Copyright (c) 2026 Mohammadreza Hajianpour.")
      (line 0 "// MIT, as moi is: see LICENSE at the root of this tree.")
      (newline out)
      (line 0 "exports ( space, type_size, radius, color, contrast_size )")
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
      ;; High contrast is Night too, but for its colours and some of its
      ;; sizes: those that are its own, and -1 for the rest
      (newline out)
      (line 0 "contrast_size(group: string, k: string) -> float {")
      (for-each
        (lambda (spec)
          (for-each (lambda (k)
                      (let ([v (value-in contrast (caddr spec) k)])
                        (unless (equal? v (value-in night (caddr spec) k))
                          (line 1 "if group == " (str (car spec)) " && k == " (str (symbol->string k)) " { return " (float v) " }"))))
                    (cadddr spec)))
        '(("space" "float" t:space (indicator xs sm md lg xl control field ring))
          ("type" "float" t:type-size (caption body control title display))
          ("radius" "float" t:radius (mark control panel pill))))
      (line 1 "return -1.0")
      (line 0 "}")
      (newline out)
      (line 0 "// theme is \"night\", \"day\" or \"contrast\"")
      (line 0 "color(theme: string, k: string) -> long {")
      (let ([colours (lambda (depth theme)
                       (for-each (lambda (k) (line depth "if k == " (str (symbol->string k)) " { return 0x" (number->string (value-in theme 't:color k) 16) " }"))
                         '(background surface control hover pressed text muted accent accent-hover
                           accent-pressed on-accent focus outline info danger))
                       (line depth "return 0"))])
        (line 1 "if theme == \"day\" {") (colours 2 day) (line 1 "}")
        (line 1 "if theme == \"contrast\" {") (colours 2 contrast) (line 1 "}")
        (colours 1 night))
      (line 0 "}")
      (close-port out)
      (display (string-append "aether: wrote " path "\n")))))

;; ---- moi's own view, laid out: what the port's dump is held to (tools/aether/project.ss) ----
(include "tools/aether/project.ss")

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
    [(= 1 (length args))
     (with-exception-handler
       (lambda (c) (when (and at-work (not (warning? c))) (display (format "aether: (in ~a)\n" at-work) (current-error-port))) (raise-continuable c))
       (lambda () (with-app (car args) (lambda () (translate (car args))))))]
    ;; what the translator is given to say: each body as moi's macros and simplify leave it
    [(and (= 2 (length args)) (string=? (car args) "--forms"))
     (set! show-forms #t)
     (with-app (cadr args) (lambda () (translate (cadr args))))]
    [else (fail "usage: tools/aether.ss ports/aether/<app> | --forms ports/aether/<app> | --theme | --oracle ports/aether/<app>")]))
