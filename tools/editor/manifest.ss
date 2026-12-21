;; Inspect annotated SDK declarations only. Do not initialize the native host,
;; evaluate user defaults or consult the project's restored dependencies.
(define (emit . row) (write row) (newline))
(define (arity args)
  (let loop ([xs args] [n 0])
    (cond [(null? xs) n]
          [(or (symbol? xs) (eq? (car xs) '&)) (list 'at-least n)]
          [else (loop (cdr xs) (+ n 1))])))
(define (call-shapes d)
  (let ([value (raw (decl-value d))])
    (case (and (pair? value) (car value))
      [(lambda) (list (cadr value))]
      [(case-lambda) (map car (cdr value))]
      [(foreign-procedure)
       (let ([args (caddr (if (eq? (cadr value) '__collect_safe) (cdr value) value))])
         (if (list? args) (list args) '()))]
      [else (arglists d)])))
;; Match generated accessors and constructors against the exported names.
;; A private slot added to the tree or to a service is not a public change.
(define (record-members buffer)
  (define entries '())
  (define (register! name type role fields)
    (when name (set! entries (cons (cons name (list type role fields)) entries))))
  (for-each (lambda (item)
    (when (eq? (head item) 'define-record-type)
      (let* ([form (raw item)] [spec (cadr form)] [type (if (pair? spec) (car spec) spec)]
             [gen (lambda (fmt . xs) (string->symbol (apply format fmt type xs)))]
             [fields (cond [(assq 'fields (cddr form)) => cdr] [else '()])])
        (register! (if (pair? spec) (cadr spec) (gen "make-~a")) type 'constructor
                   (map (lambda (f) (if (pair? f) (cadr f) f)) fields))
        (register! (if (pair? spec) (caddr spec) (gen "~a?")) type 'predicate '())
        (for-each (lambda (f)
          (let* ([field (if (pair? f) (cadr f) f)]
                 [names (if (pair? f) (cddr f) '())])
            (register! (if (pair? names) (car names) (gen "~a-~a" field)) type 'read field)
            (when (and (pair? f) (eq? (car f) 'mutable))
              (register! (if (and (pair? names) (pair? (cdr names)))
                             (cadr names) (gen "~a-~a-set!" field)) type 'write field))))
          fields))))
    (body buffer))
  entries)
(define record-cache (make-eq-hashtable))
(define (record-member d)
  (let ([b (decl-source d)])
    (and b (assq (decl-original d)
      (or (hashtable-ref record-cache b #f)
          (let ([xs (record-members b)]) (hashtable-set! record-cache b xs) xs))))))
;; Public wrappers can validate arguments before constructing a record.
(define (constructor-call d)
  (let* ([form (raw (decl-form d))]
         [last (and (pair? form) (eq? (car form) 'define) (pair? (cadr form))
                    (car (last-pair form)))]
         [entry (and (pair? last) (symbol? (car last))
                     (assq (car last) (hashtable-ref record-cache (decl-source d) '())))])
    (and entry (eq? (caddr entry) 'constructor)
         ;; A wrapper's arguments are public. Its backing slots are private.
         (list (car entry) (cadr entry) 'constructor (parameters d)))))
(define (describe module item)
  (define d (cdr item))
  (define form (decl-form d))
  (define label (car item))
  (define member-info (or (record-member d) (constructor-call d)))
  (define shapes (call-shapes d))
  (define signature (parameters d))
  (define kind
    (cond [(eq? (head form) 'define-syntax) 'macro]
          [member-info 'record-binding]
          [(pair? shapes) 'procedure]
          [(pair? signature) 'documented-call]
          [else 'value]))
  (emit 'export module label kind
    (cond [(pair? shapes) (map arity shapes)]
          [(eq? kind 'macro) 'syntax]
          [else (map (lambda (args) (if (variadic? args)
                      (list 'at-least (- (length args) 1)) (length args))) signature)])
    signature)
  (when member-info (apply emit 'record module label (cdr member-info)))
  (when (equal? module "moi/ui")
    (let ([tag (string->symbol label)])
      (define (property key) (list key (ui-arities key) (ui-conflicts key)))
      (when (ui-shape tag)
        (emit 'control tag (ui-shape tag)
              (map property (ui-required tag)) (map property (ui-optional tag)))))))
(define (describe-file file)
  (define lib (module-name file))
  (define module (join (map symbol->string lib) "/"))
  (define tier (library-tier module))
  (define entries (list-sort (lambda (a b) (string<? (car a) (car b))) (exports-for sdk-root file)))
  (unless tier (error 'manifest "Unclassified library" module))
  ;; Chez confirms the language server saw every export, including renames.
  (environment lib)
  (unless (equal? (map car entries) (list-sort string<? (map symbol->string (library-exports lib))))
    (error 'manifest "Editor and Chez disagree on exports" module))
  (emit 'library module tier (replacement lib))
  (for-each (lambda (entry) (describe module entry)) entries))
(for-each describe-file (force sdk-libraries))
