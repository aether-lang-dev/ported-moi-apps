(library (credential-check)
  (export check-credentials)
  (import (chezscheme) (only (moi test) expect)
          (prefix (moi private workers) workers/) (prefix (moi async) async/)
          (prefix (moi-crypto) crypto/) (prefix (moi-secure-storage) vault/))

  ;; Exercise the production effect adapter. Neither a consumer return value
  ;; nor an exception should be copied to the app's event stream.
  (define (check-effects)
    (let ([end (+ (real-time) 10000)] [done '()] [release? #f] [lock (make-mutex)])
      (define (receive e) (set! done (cons e done)))
      (workers/with-workers
        (lambda ()
          ((vault/perform 'first
             (lambda ()
               (let wait ()
                 (unless (with-mutex lock release?)
                   (when (>= (real-time) end) (error 'test "timeout"))
                   (sleep (make-time 'time-duration 1000000 0)) (wait)))
               'ok)) receive)
          ((vault/perform 'obsolete (lambda () (error 'test "cancelled operation ran"))) receive)
          ((async/cancel 'obsolete) receive)
          ((vault/perform 'exception (lambda () (error 'test "private detail"))) receive)
          ((vault/perform 'bytes (lambda () #vu8(4 5 6))) receive)
          (with-mutex lock (set! release? #t))
          (let poll ()
            (workers/poll-workers!)
            (when (workers/workers-pending?)
              (expect (< (real-time) end))
              (sleep (make-time 'time-duration 1000000 0))
              (poll)))))
      (expect (length done) => 3)
      (expect (member '(worker first done ok) done))
      (expect (member '(worker exception done failed) done))
      (expect (member '(worker bytes done failed) done))))

  (define (check-credentials scope)
    (check-effects)
    (let ([status (vault/with-secret scope "key"
                    (lambda (key)
                      (expect (vault/with-secret scope "record"
                                (lambda (sealed)
                                  (expect (crypto/unseal key sealed #vu8(1)) => #vu8(3 0 7))
                                  (expect (not (crypto/unseal key sealed #vu8(2)))))) => 'ok)))])
      (case status
        [(missing)
         (let ([key (crypto/generate-key)])
           (dynamic-wind
             void
             (lambda ()
               (expect (vault/put! scope "record" (crypto/seal key #vu8(3 0 7) #vu8(1))) => 'ok)
               (expect (vault/put! scope "key" key) => 'ok))
             (lambda () (crypto/wipe! key))))
         "PASS credentials created"]
        [(ok)
         (expect (vault/delete! scope "record") => 'ok)
         (expect (vault/delete! scope "key") => 'ok)
         (expect (vault/with-secret scope "key" void) => 'missing)
         "PASS credentials reopened"]
        [else (error 'check-credentials "test requires an unlocked store" status)]))))
