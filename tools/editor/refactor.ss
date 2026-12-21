;; Source edits use the original annotations. Repairing incomplete syntax
;; before an edit can make a range or a lexical scope refer to other text.
(define (workspace-edits b edits)
  (obj "changes" (obj (path->uri (buffer-path b)) (list->vector edits))))
(define (text-edit b from to value)
  (obj "range" (span b from to) "newText" value))

(define sdk-libraries
  (delay (list-sort string<?
           (filter (lambda (path) (not (starts? path (path+ scheme-root "moi/private/"))))
                   (source-files scheme-root '("sls"))))))
(define (public-sources . names)
  ;; Code actions run on cursor movement. Only parse modules with the
  ;; requested prefix. The full catalog is needed by API export alone.
  (filter (lambda (path)
            (and (or (null? names) (member (path-root (path-last path)) names))
                 (not (member (module-name path) retired-libraries))))
          (force sdk-libraries)))
(define (module-name path)
  (raw (nth (children (library-form (get-buffer path))) 1)))

(define (simple-name? name)
  (and (string? name) (positive? (string-length name))
       (char-alphabetic? (string-ref name 0))
       (for-all (lambda (c) (or (char-alphabetic? c) (char-numeric? c)
                                (memv c '(#\- #\_ #\? #\!)))) (string->list name))
       (not (member name '("as" "on" "else" "when" "fields" "define" "lambda" "define-record-type"
                           "define-syntax" "module" "include" "alias" "case-lambda" "options")))))
(define (editable? b)
  (and b (equal? "moi" (path-extension (buffer-path b)))
       (null? (buffer-errors b)) (eq? (head (imports b)) 'import)))

(define (ordinary-binding? b d)
  (let* ([token (decl-token d)] [name (id token)] [f (decl-form d)]
         [path (ancestors b (start token))] [args (nth path 1)] [outer (nth path 2)]
         [lib (library-form b)])
    (and (simple-name? name)
         (if f
             (and (memq (head f) '(def defn defview defevent defsignal defcomputed defmemo))
                  (memq f (body b))
                  (not (and lib (exists (lambda (item)
                    (or (not (id item)) (equal? name (id item))))
                    (cdr (children (nth (children lib) 2)))))))
             ;; Restrict editable binders to plain formal parameters and let
             ;; variables. Destructuring can introduce implicit field names.
             (or (and (memq (head outer) '(defn defview defmemo defevent fn))
                      (memq args (children outer))
                      (for-all id (children args)))
                 (and (eq? token (nth (children args) 0))
                      (memq (head (nth path 3)) '(let let* letrec letrec*))))))))

(define (rename-at b pos replacement)
  (guard (e [else 'null])
    (call/cc
      (lambda (return)
        (define (deny) (return 'null))
        (define hits '())
        (define selected #f)
        (define has-declaration? #f)
        (define (unsafe-template? node)
          (or (memq (head node) '(quasiquote quasisyntax))
              (and (not (literal? node)) (exists unsafe-template? (children node)))))
        (unless (and (editable? b) (not (exists unsafe-template? (body b)))) (deny))
        (let* ([d (source-target b pos)] [bindings* (bindings b)])
          (unless (and d (eq? b (decl-source d)) (ordinary-binding? b d)) (deny))
          (let* ([key (id (decl-token d))] [size (string-length key)])
            (when (and replacement
                       (or (not (simple-name? replacement)) (lookup bindings* replacement)))
              (deny))
            (walk-identifiers b
              (lambda (a stack)
                (let* ([name (id a)] [read? (cell-read? b name)]
                       [base (car (split-dots (read-name name read?)))]
                       [from (+ (start a) (if read? 1 0))] [to (+ from size)]
                       [declaration? (eq? a (decl-token d))])
                  ;; Even an unresolved use could become captured by this edit.
                  (when (equal? base replacement) (deny))
                  (when (equal? base key)
                    (let ([xs (append (locals b stack (start a)) bindings*)])
                      (when (or declaration? (same-decl? d (lookup xs key)))
                        (when (and replacement (lookup xs replacement)) (deny))
                        (cond
                          [(or (field-context xs (cons a stack))
                               (property-at b (cons a stack))
                               (and (eq? a (nth (children (nth stack 0)) 0))
                                    (eq? (head (nth stack 1)) 'on)
                                    (eq? (nth stack 0) (nth (children (nth stack 1)) 1))))
                           (void)]
                          [(exists (lambda (form) (memq (head form) '(match fields defstruct))) stack)
                           (deny)]
                          [else
                           (unless (equal? name (substring (buffer-text b) (start a) (end a))) (deny))
                           (when declaration? (set! has-declaration? #t))
                           (when (<= from pos to) (set! selected (span b from to)))
                           (when replacement
                             (set! hits (cons (text-edit b from to replacement) hits)))])))))))
            (unless (and selected has-declaration?) (deny))
            (if replacement (workspace-edits b (reverse hits))
                (obj "range" selected "placeholder" key))))))))

;; Never install software as a side effect of opening a document.
(define catalog-names
  (delay
    (guard (e [else '()])
      (let ([index (json:parse (source-text (path+ sdk-root "registry/registry-v2.json")))])
        (map (lambda (item) (get item "name")) (vector->list (get index "packages")))))))
(define (import-library-name b entry)
  (let loop ([spec (lower-import b (raw entry))])
    (if (memq (car spec) '(only except rename prefix for library))
        (loop (cadr spec)) spec)))
(define (package-issues b)
  (if (not (editable? b)) '()
      (let ([root (project-root b)])
        (filter-map
          (lambda (a)
            (guard (e [else #f])
              (let* ([lib (import-library-name b a)] [key (symbol->string (car lib))])
                (and (not (equal? key "moi")) (member key (force catalog-names))
                     (not (module-path root lib))
                     (let ([pin (package-root root key)])
                       (make-issue (start a) (end a)
                         (cond [(not pin) (format "Missing package ~a. Review moi info ~a, then run moi add ~a from the project." key key key)]
                               [(not (file-directory? pin)) (format "Restore ~a with moi deps . for the selected target and flavor." key)]
                               [else (format "No such library in restored package ~a. Check the import path." key)])))))))
          (cdr (children (imports b)))))))

(define (import-actions b params)
  (guard (e [else '()])
    (let ([only (get params "context" "only")])
      (if (not (and (editable? b) (or (not only) (member "quickfix" (vector->list only))))) '()
          (let* ([text (buffer-text b)] [pos (offset-of text (get params "range" "start"))]
                 [forms (ancestors b pos)] [token (nth forms 0)] [name (id token)]
                 [header (imports b)] [at (- (end header) 1)]
                 [slash (and name (let loop ([i 0])
                                   (and (< i (string-length name))
                                        (if (char=? (string-ref name i) #\/) i (loop (+ i 1))))))])
            (if (or (not slash) (<= pos at) (exists literal? forms)
                    (lookup (at-bindings b pos) name)) '()
                (let* ([ns (substring name 0 slash)] [key (substring name (+ slash 1) (string-length name))]
                       [indent (+ 2 (get (position-of text (start header)) "character"))]
                       [newline (if (memv #\return (string->list text)) "\r\n" "\n")]
                       [existing (cdr (children header))])
                  (filter-map
                    (lambda (path)
                      (guard (e [else #f])
                        (let* ([lib (module-name path)] [label (join (map symbol->string lib) "/")])
                          (and (equal? ns (symbol->string (car (last-pair lib))))
                               (not (exists (lambda (a) (equal? lib (import-library-name b a))) existing))
                               (lookup (exports-for sdk-root path) key)
                               (application-imports "import" (append (map raw existing) (list (string->symbol label))))
                               (obj "title" (string-append "Import " label) "kind" "quickfix"
                                    "edit" (workspace-edits b
                                      (list (text-edit b at at (string-append newline (make-string indent #\space) label)))))))))
                    (public-sources ns)))))))))
