;; Keep CLI compilation out of the hot path. The source checkout owns
;; this object, independent of any project or its selected target.
(define (cli-inputs)
  (append (map (lambda (n) (path "tools/cli" n))
               (filter (lambda (n) (ends? n ".ss")) (names "tools/cli")))
          '("tools/moi.ss" "tools/plan.ss" "tools/compile-settings.ss" "tools/language.ss"
            "scheme/moi/private/vocabulary.ss" "tools/live/client.ss" "tools/editor/metadata.ss"
            "scheme/moi/private/braces.sls" "scheme/moi/private/capabilities.sls" "scheme/moi/json.sls")))
(define (cli-key)
  (hash-strings
    (append (list machine-name (scheme-version))
            (map (lambda (f) (cat f ":" (hash-file f))) (cli-inputs)))))
(define (cli-object)
  (define d (under root "build/cache/cli"))
  (define obj-file (under d (cat machine-name ".so")))
  (define stamp (cat obj-file ".hash"))
  (define key (cli-key))
  (unless (and (file? obj-file) (file? (safe! stamp))
               (equal? (text stamp) (cat key (hash-file obj-file))))
    (scratch d
      (lambda (tmp)
        (let ([out (path tmp "main.so")])
          (parameterize ([compile-file-message #f])
            (compile-file "tools/cli/main.ss" out))
          (ensure (equal? key (cli-key)) "CLI sources changed during compilation")
          (commit-file out obj-file)
          (publish-bytes stamp (string->utf8 (cat key (hash-file obj-file))))))))
  obj-file)
;; Never retry a command after entering it. A read-only SDK can still
;; run directly from source. Release both locks before dispatch or pinning.
(define (load-cli)
  (let ([loaded? #f])
    (unless (or (equal? "off" (env "MOI_CACHE"))
                (null? (command-line-arguments))
                (member (car (command-line-arguments)) '("help" "clean")))
      (let ([entering? #f])
        (guard (e [entering? (raise e)] [else (void)])
          (with-lock #f #t
            (lambda ()
              (with-writer "launcher"
                (lambda ()
                  (let ([f (cli-object)])
                    (set! entering? #t)
                    (load f)
                    (set! loaded? #t)))))))))
    (unless loaded? (load "tools/cli/main.ss"))))
(guard (e [else (display-condition e (current-error-port)) (newline (current-error-port)) (exit 1)])
  (load-cli)
  (main))
