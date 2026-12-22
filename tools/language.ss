;; Compile .moi through the Chez program and library compilers. Only the module header is staged. moi-source reads
;; the original annotated forms in the lexical context of that header.
(include "scheme/moi/private/vocabulary.ss")

(define (moi-file? path) (equal? (path-extension path) "moi"))

(define (application-entry source work)
  (cond
    [(moi-file? source) (stage-application source (string-append work "/entry.ss") #f)]
    [(let ([first (call-with-input-file source read)])
       (and (pair? first) (eq? (car first) 'import))) source]
    [else (error 'moi (format "~a:1:1: start a Scheme program with explicit (import ...)" source))]))

(define (stage-application source path library?)
  (define first (call-with-input-file source read))
  (define (imports header)
    (unless (and (list? header) (pair? header) (eq? (car header) 'import))
      (error 'moi (format "~a:1:1: start with (import ...)" source)))
    `(import ,@application-prelude ,@(application-imports source (cdr header))))
  (define (stage header)
    (let ([decl (imports header)])
      (list decl `(moi-source ,source ,(retired-bindings (cdr decl))))))
  (define forms
    (if library?
        (begin
          (unless (and (list? first) (>= (length first) 4) (eq? (car first) 'library)
                       (pair? (caddr first)) (eq? (caaddr first) 'export))
            (error 'moi (format "~a:1:1: expected a library with export and import" source)))
          `((library ,(cadr first) ,(caddr first) ,@(stage (cadddr first)))))
        (stage first)))
  (call-with-output-file path
    (lambda (p) (for-each (lambda (form) (write form p) (newline p)) forms))
    'replace)
  path)

(define (with-application-libraries work thunk)
  (let ([compile (compile-library-handler)] [n 0])
    (define (build src obj)
      (if (moi-file? src)
          (begin
            (set! n (+ n 1))
            (compile (stage-application src (format "~a/library-~a.sls" work n) #t) obj))
          (compile src obj)))
    (parameterize ([library-extensions (cons '(".moi" . ".so") (library-extensions))]
                   [compile-library-handler build])
      (thunk))))
