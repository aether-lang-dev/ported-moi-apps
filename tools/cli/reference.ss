;; Stage only the data the editor reads. No plugin, library, build script
;; or application is loaded, even for an archive targeting another SDK.
;; Historical prose is only used when rebuilding the versioned documentation.
;; Never let the editor or package resolver infer metadata from another release.
(define historical-guides
  (delay (vector->list (read-json "registry/legacy-editor.json"))))
(define (historical-editor sha)
  (let ([item (find (lambda (group) (member sha (array group "archives")))
                    (force historical-guides))])
    (and item (obj '("schema" . 2) (cons "libraries" (ref item "libraries"))))))
(define (stage-reference! dir pkg entries)
  (define n (ref pkg "name"))
  (define sha (ref pkg "sha256"))
  (define dest (under dir sha))
  (define metadata (assoc "moi-editor.json" entries))
  (define strict? (and metadata (eqv? 2 (ref (json:parse (utf8->string (cdr metadata))) "schema"))))
  (distinct! (map car entries))
  (let* ([archive? (and (ref pkg "sdk") (not (compatible? (ref pkg "sdk"))))]
         [doc (cond [strict? (cdr metadata)]
                    [(and archive? metadata)
                     (let ([old (json:parse (utf8->string (cdr metadata)))])
                       (ensure (eqv? 1 (ref old "schema")) "Unknown historical editor schema")
                       (string->utf8 (json:stringify (with old "schema" 2))))]
                    [archive? (let ([old (historical-editor sha)]) (and old (string->utf8 (json:stringify old))))]
                    [metadata (fail "Expected editor schema 2")]
                    [else #f])])
    (when doc
      (read-editor-metadata doc (lambda (k) (assoc (cat "src/" k ".sls") entries)))
      (save (path dest "moi-editor.json") doc)))
  (for-each (lambda (p)
    (when (starts? (car p) "src/")
      (save (under dest (destination n (car p))) (cdr p)))) entries)
  (write-json (path dest "moi.json") (obj (cons "dependencies" (obj (cons n pkg)))))
  (with (with pkg "strict" strict?) "current" (and (ref pkg "sdk") (compatible? (ref pkg "sdk")) #t)))

(define (generate-reference! dir packages out)
  (write-json (path dir "catalog.json") (list->vector packages))
  (run scheme "--libdirs" "scheme" "--script" "tools/editor.ss" "api" "catalog" dir out))
(define (verify-reference! spec entries sha)
  (scratch (under root "build/scratch")
    (lambda (dir)
      (generate-reference! dir (list (stage-reference! dir (with spec "sha256" sha) entries)) ""))))
(when (and (eq? action 'tools) (equal? input "reference"))
  (ensure output "Use moi tools reference --output DIRECTORY")
  (when (option 'source) (set! location (absolute (option 'source))))
  (for-each (lambda (f) (no-clobber (path output f))) '("index.html" "packages.json" "api.json"))
  (scratch (under root "build/scratch")
    (lambda (dir)
      (define (prepare pkg)
        (define sha (ref pkg "sha256"))
        (define src (ref pkg "source"))
        (define entries
          (if (starts? src "https://") (archive-entries root src sha)
              (archive-entries (parent src) (leaf src) sha)))
        (define spec (json:parse (utf8->string (cdr (assoc "moi-package.json" entries)))))
        (ensure (and (equal? (ref spec "name") (ref pkg "name"))
                     (equal? (ref spec "version") (ref pkg "version"))) "Wrong reference archive ~a" src)
        (when (compatible? (ref pkg "sdk")) (match-registry! pkg (check-package entries #f)))
        (stage-reference! dir (without pkg "source") entries))
      (mkdirs output)
      (generate-reference! dir (map prepare (list-sort release-order? (registry))) output))))
