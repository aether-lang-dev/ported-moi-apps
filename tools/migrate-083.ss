;; Second pass over the intermediate application (including older upgrades).
;; Preserve trivia between tokens. Never infer a name for a destructured
;; record or silently change the procedure semantics of Scheme cond =>.
(define (migrate-083 input)
  (define port (open-string-input-port input))
  (define sfd (make-source-file-descriptor file (open-bytevector-input-port (string->utf8 input)) #t))
  (define (delim a) (string-ref input (start a)))
  (define (open! a s) (replace (start a) (+ 1 (start a)) s))
  (define (close! a s) (replace (- (end a) 1) (end a) s))
  (define (before! a s) (replace (start a) (start a) s))
  (define (after! a s) (replace (end a) (end a) s))
  ;; Removing row delimiters must not join adjacent identifiers or numbers.
  (define (separate! rows)
    (when (and (pair? rows) (pair? (cdr rows)))
      (when (= (end (car rows)) (start (cadr rows))) (before! (cadr rows) " "))
      (separate! (cdr rows))))
  (define (row? a) (and (list? (raw a)) (= (length (raw a)) 2)))
  (define (block? a) (and (list? (raw a)) (char=? (delim a) #\{)))
  (define (field! rows owner)
    (unless (or (null? rows) (block? (car rows)))
      (report owner "use dotted fields")
      (separate! rows)
      (before! (car rows) "{")
      (after! (car (last-pair rows)) "}")
      (for-each
        (lambda (item)
          (cond [(symbol? (raw item)) (before! item ".")]
                [(and (row? item) (symbol? (car (raw item))))
                 (open! item "") (before! (car (parts item)) ".") (close! item "")
                 (walk (cadr (parts item)) 0)]
                [else (review item "check field or default")]))
        rows)))
  (define (bindings a tag)
    (when (and (list? (raw a)) (char=? (delim a) #\())
      (if (for-all row? (parts a))
          (begin
            (report a "flatten bindings")
            (separate! (parts a))
            (open! a "[") (close! a "]")
            (for-each (lambda (row)
                        (open! row "") (close! row "")
                        (let ([key (car (parts row))])
                          (when (and (memq tag '(let-values let*-values)) (list? (raw key)))
                            (open! key "[") (close! key "]"))))
                      (parts a)))
          (review a "check local bindings"))))
  (define (branch a kind)
    (let ([xs (parts a)])
      (when (and (list? xs) (pair? xs))
        (let* ([head (car xs)] [key (raw head)]
               [event? (and (eq? key 'on) (pair? (cdr xs)))]
               [pat (if event? (cadr xs) head)])
          (when (char=? (delim a) #\[) (open! a "(") (close! a ")"))
          (cond
            [(eq? kind 'cond)
             (cond [(and (eq? key 'when) (>= (length xs) 4) (eq? '=> (raw (caddr xs)))) (void)]
                   [(or (null? (cdr xs)) (eq? '=> (raw (cadr xs))))
                    (unless (eq? key 'else) (review a "expand test-only or recipient cond branch explicitly"))]
                   [else
                    (unless (eq? key 'else) (before! head "when "))
                    (after! head (if (= (end head) (start (cadr xs))) " => " " =>"))])]
            [(and (pair? (raw pat)) (list? (raw pat)) (symbol? (car (raw pat)))
                  (or event? (prefix? (symbol->string (car (raw pat))) ":")))
             (let ([items (parts pat)])
               (open! pat (if event? "" "on "))
               (when event? (before! (car items) ":"))
               (if (null? (cdr items)) (after! (car items) " [") (before! (cadr items) "["))
               (close! pat "]")
               (report a "separate message tag and arguments"))])
          (for-each (lambda (item) (walk item 0)) xs)))))
  (define (define-parameters! tail)
    (define (brackets a)
      (when (and (list? (raw a)) (char=? (delim a) #\())
        (open! a "[") (close! a "]")))
    (when (pair? tail)
      (cond
        [(string? (raw (car tail))) (define-parameters! (cdr tail))]
        [(eq? 'case (raw (car tail)))
         (for-each
           (lambda (arm)
             (when (pair? (raw arm))
               (when (char=? (delim arm) #\[) (open! arm "(") (close! arm ")"))
               (brackets (car (parts arm)))))
           (cdr tail))]
        [else (brackets (car tail))])))
  (define (walk a depth)
    (let ([x (raw a)])
      (when (and (pair? x) (list? x))
        (let* ([xs (parts a)] [tag (car x)] [n (length x)]
               [name (and (symbol? tag) (symbol->string tag))]
               [next (case tag [(quasiquote quasisyntax) (+ depth 1)]
                        [(unquote unquote-splicing unsyntax unsyntax-splicing) (max 0 (- depth 1))]
                        [else depth])])
          (define (children) (for-each (lambda (item) (walk item next)) xs))
          (cond
            [(or (> depth 0) (> next 0)) (children)]
            [(memq tag '(quote syntax import export)) (void)]
            [(block? a)
             (when (and (pair? (cdr xs)) (symbol? (cadr x))
                        (not (prefix? (symbol->string (cadr x)) ".")))
               (review a "replace record destructuring with a name and explicit field reads"))
             (for-each (lambda (item) (walk item 0)) (cdr xs))]
            [(char=? (delim a) #\[) (children)]
            [(and (memq tag '(defn fn defview defmemo)) (>= n 2))
             (define-parameters! (list-tail xs (if (eq? tag 'fn) 1 2)))
             (children)]
            [(and (eq? tag 'defstruct) (>= n 3)) (field! (cddr xs) a)]
            [(and name (exists (lambda (suffix)
                                 (let ([i (- (string-length name) (string-length suffix))])
                                   (and (> i 0) (string=? suffix (substring name i (string-length name))))))
                               '("-new" "-update")))
             (let-values ([(args rows) (partition (lambda (item) (not (char=? (delim item) #\[))) (cdr xs))])
               (cond [(null? rows) (children)]
                     [(and (equal? (append args rows) (cdr xs)) (for-all row? rows))
                      (for-each (lambda (item) (walk item 0)) args)
                      (field! rows a)]
                     [else (review a "check named fields")]))]
            [(and (memq tag '(let let* bind letrec letrec* let-values let*-values)) (>= n 3))
             (bindings (if (and (eq? tag 'let) (symbol? (cadr x))) (caddr xs) (cadr xs)) tag)
             (children)]
            [(eq? tag 'cond) (for-each (lambda (item) (branch item tag)) (cdr xs))]
            [(and (eq? tag 'defevent) (>= n 4)) (for-each (lambda (item) (branch item tag)) (cdddr xs))]
            [(and (eq? tag 'match) (>= n 3) (pair? (car (last-pair x))) (eq? 'else (caar (last-pair x))))
             (walk (cadr xs) 0)
             (for-each (lambda (item) (branch item tag)) (cddr xs))]
            [else (children)])))))
  (set! edits '())
  (let loop ([fp 0])
    (let-values ([(x next) (get-datum/annotations port sfd fp)])
      (unless (eof-object? x) (walk (group-patterns x) 0) (loop next))))
  (render input))
