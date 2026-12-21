(library (moi private braces)
  (export group-patterns application-form lower-application-form)
  (import (chezscheme))

  (define field-block (gensym "named-fields"))

  (define (raw a) (if (annotation? a) (annotation-stripped a) a))
  (define (expr a) (if (annotation? a) (annotation-expression a) a))
  (define (wrap x first last)
    (if (annotation? first)
        (let* ([s (annotation-source first)]
               [span (if (eq? first last) s
                         (make-source-object (source-object-sfd s) (source-object-bfp s)
                           (source-object-efp (annotation-source last))))])
          (make-annotation x span (if (pair? x) (map raw x) x)))
        x))
  (define (bad x why)
    (syntax-violation 'moi why (datum->syntax #'group-patterns x)))

  ;; Chez reads braces as individual symbols. Group only those tokens,
  ;; preserving the actual source spans of the type and every binding.
  ;; REPL, editor and compiler all depend on the same grouping rules.
  (define (group-patterns form)
    (define (brace? x name)
      (and (eq? (raw x) name)
           (or (not (annotation? x))
               (let ([s (annotation-source x)])
                 (= 1 (- (source-object-efp s) (source-object-bfp s)))))))
    (define left (string->symbol "{"))
    (define right (string->symbol "}"))
    (define (group xs depth opening)
      (let loop ([xs xs] [acc '()])
        (cond
          [(null? xs)
           (when opening (bad opening "missing } in field block"))
           (values (reverse acc) '())]
          [(and (zero? depth) (brace? (car xs) right))
           (unless opening (bad (car xs) "unexpected } in field block"))
           (values (wrap (cons (wrap field-block opening opening) (reverse acc)) opening (car xs)) (cdr xs))]
          [(and (zero? depth) (brace? (car xs) left))
           (let-values ([(pattern tail) (group (cdr xs) depth (car xs))])
             (loop tail (cons pattern acc)))]
          [else (loop (cdr xs) (cons (walk (car xs) depth) acc))])))
    (define (walk a depth)
      (let ([xs (expr a)])
        (cond
          [(and (vector? xs) (positive? depth))
           (let ([items (vector-map (lambda (item) (walk item depth)) xs)])
             (if (annotation? a)
                 (make-annotation items (annotation-source a) (vector-map raw items))
                 items))]
          [(not (and (pair? xs) (list? xs))) a]
          [(and (zero? depth) (memq (raw (car xs)) '(quote syntax))) a]
          [else
           (let* ([d (case (raw (car xs))
                       [(quasiquote quasisyntax) (+ depth 1)]
                       [(unquote unquote-splicing unsyntax unsyntax-splicing) (max 0 (- depth 1))]
                       [else depth])])
             (let-values ([(items tail) (group xs d #f)])
               (if (and (= (length xs) (length items)) (for-all eq? xs items)) a (wrap items a a))))])))
    (when (or (brace? form left) (brace? form right))
      (bad form "field blocks belong inside a form"))
    (walk form 0))

  ;; Chez reads square brackets as lists. Check delimiters against the
  ;; original buffer, then lower to the same annotated forms the Scheme
  ;; macros consume. Synthetic groups span only their own source tokens.
  (define (application-form form text)
    (lower-application-form (group-patterns form) text))
  (define (lower-application-form form text)
    (define (start a) (source-object-bfp (annotation-source a)))
    (define (at x a)
      (let ([original (expr a)])
        (if (and (pair? x) (pair? original) (= (length x) (length original))
                 (for-all eq? original x))
            a (wrap x a a))))
    (define (check a opener why)
      (unless (and (list? (raw a)) (or (not text) (char=? opener (string-ref text (start a)))))
        (bad a why)))
    (define (marked? a char)
      (and (symbol? (raw a))
           (let ([s (symbol->string (raw a))])
             (and (> (string-length s) 1) (char=? char (string-ref s 0))))))
    (define (strip a)
      (let ([s (symbol->string (raw a))])
        (at (string->symbol (substring s 1 (string-length s))) a)))
    (define (block? a) (and (pair? (raw a)) (eq? (car (raw a)) field-block)))
    (define (fields a declaration?)
      (let loop ([xs (cdr (expr a))])
        (if (null? xs) '()
            (let ([token (car xs)])
              (unless (marked? token #\.)
                (bad token "expected .field in braces. Replace record destructuring with a parameter and object.field reads"))
              (let ([key (strip token)])
                (when (memv #\. (string->list (symbol->string (raw key))))
                  (bad token "expected a single .field name"))
                (if (or (null? (cdr xs)) (marked? (cadr xs) #\.))
                    (if declaration? (cons key (loop (cdr xs))) (bad token "expected a value after .field"))
                    (cons (wrap (list key (walk (cadr xs) 0)) token (cadr xs)) (loop (cddr xs)))))))))
    ;; Only reject a legacy pattern in a binding position. A variable or
    ;; procedure named fields is still legal in an ordinary expression.
    (define (pattern! a)
      (when (and (list? (raw a)) (pair? (raw a)))
        (case (car (raw a))
          [(fields) (bad a "replace record destructuring with a name and explicit field reads")]
          [(list vector) (for-each pattern! (cdr (expr a)))])))
    (define (bindings a kind)
      (check a #\[ "expected flat bindings [name expression ...]")
      (at (let loop ([xs (expr a)])
            (if (null? xs) '()
                (let ([key (car xs)])
                  (when (null? (cdr xs)) (bad key "missing expression in flat bindings [name expression ...]"))
                  (case kind
                    [(let-values let*-values) (check key #\[ "expected [names ...] in a values binding")]
                    [(bind) (pattern! key)]
                    [else (unless (symbol? (raw key)) (bad key "expected a name in flat bindings [name expression ...]"))])
                  (cons (wrap (list (walk key 0) (walk (cadr xs) 0)) key (cadr xs)) (loop (cddr xs)))))) a))
    (define (condition branch last?)
      (define xs (expr branch))
      (check branch #\( "expected (when test => result) or (else => result)")
      (let ([fallback? (and (pair? xs) (eq? (raw (car xs)) 'else))])
        (unless (and (>= (length xs) (if fallback? 3 4))
                     (or fallback? (eq? (raw (car xs)) 'when))
                     (eq? (raw (if fallback? (cadr xs) (caddr xs))) '=>))
          (bad branch "expected (when test => result) or (else => result)"))
        (when (and fallback? (not last?)) (bad branch "else must be the final cond branch"))
        (at (list (if fallback? (at #t (car xs)) (walk (cadr xs) 0))
                  (cons-body (if fallback? (cddr xs) (cdddr xs)) branch)) branch)))
    (define (cons-body body branch)
      (if (null? (cdr body)) (walk (car body) 0)
          (at (cons (at 'begin (car body)) (each body 0)) branch)))
    (define (arm branch event?)
      (define xs (expr branch))
      (check branch #\( "enclose each branch in parentheses")
      (cond
        [(and (pair? xs) (eq? (raw (car xs)) 'on))
         (unless (and (>= (length xs) 4) (marked? (cadr xs) #\:))
           (bad branch "expected (on :tag [arguments ...] => result)"))
         (let ([tag (cadr xs)] [args (caddr xs)])
           (check args #\[ "expected [arguments ...] after :tag, or [] for no arguments")
           (for-each pattern! (expr args))
           (let ([pattern (wrap (cons (if event? (strip tag) tag) (each (expr args) 0)) tag args)]
                 [body (each (cdddr xs) 0)])
             (at (if event? (list* (car xs) pattern body) (cons pattern body)) branch)))]
        [(and (pair? xs) (pair? (raw (car xs))) (marked? (car (expr (car xs))) #\:))
         (bad (car xs) "write a tagged match as (on :tag [arguments ...] => result)")]
        [else (unless (null? xs) (pattern! (car xs))) (at (each xs 0) branch)]))
    (define (each xs depth) (map (lambda (x) (walk x depth)) xs))
    (define (lower a xs tag)
      (define n (length xs))
      (cond
        [(memq tag '(import export)) a]
        [(eq? tag field-block) (bad a "use a parameter and object.field reads instead of record destructuring")]
        [(memq tag '(defn fn defmemo defview))
         (let* ([tail (list-tail xs (min n (if (eq? tag 'fn) 1 2)))]
                [args (if (and (pair? tail) (string? (raw (car tail)))) (cdr tail) tail)])
           (when (pair? args)
             (if (eq? 'case (raw (car args)))
                 (for-each
                   (lambda (clause)
                     (when (and (pair? (raw clause)) (list? (car (raw clause))))
                       (for-each pattern! (expr (car (expr clause))))))
                   (cdr args))
                 (when (list? (raw (car args)))
                   (check (car args) #\[ "expected parameters in [brackets]")
                   (for-each pattern! (expr (car args)))))))
         (at (each xs 0) a)]
        [(and (memq tag '(if-let when-let)) (> n 1) (pair? (raw (cadr xs))))
         (pattern! (car (expr (cadr xs))))
         (at (each xs 0) a)]
        [(eq? tag 'defstruct)
         (unless (and (= n 3) (block? (caddr xs))) (bad a "expected (defstruct Name {.field .optional default})"))
         (at (list* (car xs) (cadr xs) (fields (caddr xs) #t)) a)]
        [(and (memq tag '(let let* letrec letrec* let-values let*-values bind)) (>= n 3))
         (let* ([named? (and (eq? tag 'let) (symbol? (raw (cadr xs))))]
                [tail (if named? (cddr xs) (cdr xs))])
           (at (append (if named? (list (car xs) (cadr xs)) (list (car xs)))
                       (cons (bindings (car tail) tag) (each (cdr tail) 0))) a))]
        [(eq? tag 'cond)
         (at (cons (car xs)
               (let loop ([arms (cdr xs)])
                 (if (null? arms) '()
                     (cons (condition (car arms) (null? (cdr arms))) (loop (cdr arms)))))) a)]
        [(and (eq? tag 'defevent) (>= n 4))
         (check (caddr xs) #\[ "expected [state event]")
         (at (list* (car xs) (cadr xs) (caddr xs)
               (map (lambda (branch) (arm branch #t)) (cdddr xs))) a)]
        [(and (eq? tag 'match) (>= n 3))
         (at (list* (car xs) (walk (cadr xs) 0)
               (map (lambda (branch) (arm branch #f)) (cddr xs))) a)]
        [(and (> n 1) (block? (car (last-pair xs))))
         (at (append (each (list-head xs (- n 1)) 0) (fields (car (last-pair xs)) #f)) a)]
        [else
         (when (and text (symbol? tag) (> n 1)
                    (let ([s (symbol->string tag)])
                      (exists (lambda (suffix)
                                (let ([i (- (string-length s) (string-length suffix))])
                                  (and (> i 0) (string=? suffix (substring s i (string-length s))))))
                              '("-new" "-update")))
                    (char=? (string-ref text (start (car (last-pair xs)))) #\[))
           (bad a "write named fields as {.field value ...}"))
         (at (each xs 0) a)]))
    (define (walk a depth)
      (let ([xs (expr a)])
        (cond
          [(and (vector? xs) (positive? depth))
           (let ([items (each (vector->list xs) depth)])
             (if (annotation? a)
                 (make-annotation (list->vector items) (annotation-source a) (list->vector (map raw items)))
                 (list->vector items)))]
          [(not (and (pair? xs) (list? xs))) a]
          [else
           (let ([tag (raw (car xs))])
             (cond
               [(and (zero? depth) (memq tag '(quote syntax))) a]
               [(memq tag '(quasiquote quasisyntax)) (at (each xs (+ depth 1)) a)]
               [(and (positive? depth) (memq tag '(unquote unquote-splicing unsyntax unsyntax-splicing)))
                (at (each xs (- depth 1)) a)]
               [(positive? depth) (at (each xs depth) a)]
               [(and text (char=? #\[ (string-ref text (start a)))) (at (each xs depth) a)]
               [else (lower a xs tag)]))])))
    (walk form 0)))
