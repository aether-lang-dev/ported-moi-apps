;; Render the same declarations, signatures and examples as hover. The
;; resolver prepares external libraries. Nothing here loads their code.
(define api-version (call-with-input-file "VERSION" get-line))
(define (entry-id e) (string-append (get e "module") " " (get e "name")))
(define (entry-before? a b) (string<? (entry-id a) (entry-id b)))
(define (api-index project packages . release)
  (define entries '())
  (define (add module symbol name binding)
    (let* ([file (origin binding)] [pkg (and file (starts? file archive-prefix))]
           [path (cond [pkg (string-append "src/" (substring file (+ 65 (string-length archive-prefix)) (string-length file)))]
                       [(and file (starts? file scheme-root)) (substring file (+ 1 (string-length sdk-root)) (string-length file))]
                       [else #f])]
           [line (and path (decl-token binding)
                     (+ 1 (get (position-of (buffer-text (decl-source binding)) (start (decl-token binding))) "line")))]
           [source (cond [(and path (starts? path "scheme/moi/private/"))
                          (string-append "scheme/" module ".sls")]
                         [path (string-append path (if line (format "#L~a" line) ""))]
                         [else #f])]
           [entry (obj "module" module "name" name "symbol" symbol
                       "details" (or (reference-entry binding) #f)
                       "signature" (detail name binding)
                       "documentation" (documentation name binding)
                       "source" source "tier" (cond [(library-tier module) => symbol->string] [else #f]))])
      (when (and (or (library-tier module) (equal? module "prelude")) (string=? "" (get entry "documentation")))
        (error 'reference "Missing public help" module name))
      (set! entries (cons entry entries))))
  (define (library-entries root file)
    (let* ([lib (module-name file)] [module (join (map symbol->string lib) "/")]
           [prefix (if (equal? lib '(moi syntax)) ""
                       (string-append (symbol->string (car (last-pair lib))) "/"))])
      (let ([exports (exports-for root file)])
        (when (and (pair? release) (car release)) (check-guides! module file exports))
        (for-each (lambda (item) (add module (car item) (string-append prefix (car item)) (cdr item))) exports))))
  (when (null? release)
    (for-each (lambda (file) (library-entries sdk-root file)) (public-sources)))
  (for-each
    (lambda (key)
      (let ([dir (package-root project key)])
        (unless (and dir (file-directory? dir))
          (error 'api "Package sources are missing. Run moi deps . in the project first." key))
        (for-each (lambda (path) (library-entries project path)) (source-files dir '("sls")))))
    packages)
  (when (null? release)
    (vector-for-each
      (lambda (sym) (add "prelude" (symbol->string sym) (symbol->string sym) (core-decl sym)))
      (hashtable-keys core-guides)))
  (list-sort entry-before? entries))

(define (search-api query entries)
  (define q (string-foldcase query))
  (define n (string-length q))
  (define (contains? text)
    (let* ([s (string-foldcase text)] [limit (- (string-length s) n)])
      (let loop ([i 0])
        (and (<= i limit)
             (or (string=? q (substring s i (+ i n))) (loop (+ i 1)))))))
  (define (print-entry entry)
    (when (get entry "archived") (display "[archived] "))
    (printf "~a   ~a\n" (or (get entry "release") (get entry "module")) (get entry "signature"))
    (unless (zero? n) (printf "~a\n\n" (get entry "documentation"))))
  (let* ([exact (filter (lambda (e) (string-ci=? (get e "name") q)) entries)]
         [results (if (pair? exact) exact
                      (filter (lambda (e) (or (contains? (entry-id e))
                                              (contains? (get e "signature"))
                                              (contains? (get e "documentation"))
                                              (contains? (or (get e "summary") "")))) entries))])
    (for-each print-entry results)
    (printf "~a results in moi ~a\n" (length results) api-version)))

(define (escape-html s)
  (let ([p (open-output-string)])
    (string-for-each (lambda (c)
      (case c [(#\&) (display "&amp;" p)] [(#\<) (display "&lt;" p)]
              [(#\>) (display "&gt;" p)] [else (write-char c p)])) s)
    (get-output-string p)))
(define (html-page entries . packages)
  (define out (open-output-string))
  (display (source-text "tools/editor/reference.html") out)
  (display "<template id=\"mascot\">" out)
  (display (source-text "assets/moi.svg") out)
  (display "</template>" out)
  ;; Text in a template, never executable markup or a JavaScript string.
  (display "<template id=\"data\">" out)
  (display (escape-html (json:stringify (obj "sdk" api-version "entries" (list->vector entries)
                       "packages" (if (null? packages) '#() (car packages))))) out)
  (display "</template></body></html>\n" out)
  (get-output-string out))
(define (export-api path entries)
  (let ([text (if (equal? (path-extension path) "json")
                  (json:stringify (obj "schema" 1 "sdk" api-version "entries" (list->vector entries)))
                  (html-page entries))])
    (call-with-port (open-file-output-port path)
      (lambda (p) (put-bytevector p (string->utf8 text))))
    (printf "Exported ~a entries to ~a\n" (length entries) path)))

(define (diff-api path entries)
  (define previous (json:parse (source-text path)))
  (define (table items)
    (let ([t (make-hashtable string-hash string=?)])
      (for-each (lambda (entry)
        (let ([key (entry-id entry)] [sig (get entry "signature")])
          (when (or (hashtable-contains? t key) (not (string? sig)))
            (error 'api "Duplicate or malformed signature" key))
          (hashtable-set! t key sig))) items)
      t))
  (unless (and (equal? (get previous "schema") 1) (vector? (get previous "entries")))
    (error 'api "Expected a schema 1 snapshot from moi api export"))
  (let* ([old (vector->list (get previous "entries"))] [a (table old)] [b (table entries)]
         [count 0])
    (define (change kind id text)
      (set! count (+ count 1))
      (printf "~a  ~a  ~a\n" kind id text))
    (for-each (lambda (entry)
      (let* ([key (entry-id entry)] [new (hashtable-ref b key #f)] [before (get entry "signature")])
        (cond [(not new) (change "Removed" key before)]
              [(not (equal? before new)) (change "Changed" key (string-append before " -> " new))])))
      (list-sort entry-before? old))
    (for-each (lambda (entry)
      (let ([key (entry-id entry)])
        (unless (hashtable-contains? a key) (change "Added" key (get entry "signature"))))) entries)
    (printf "~a public signature changes (~a -> ~a)\n" count (get previous "sdk") api-version)))

(define (api action project arg . packages)
  (let ([entries (api-index (slashes project) packages)])
    (case (string->symbol action)
      [(search list show open) (discover-api action arg entries packages (slashes project))]
      [(export) (export-api arg entries)]
      [(diff) (diff-api arg entries)])))
(include "tools/editor/catalog.ss")
(if (equal? (cadr (command-line-arguments)) "catalog")
    (apply make-catalog (cddr (command-line-arguments)))
    (apply api (cdr (command-line-arguments))))
