;; Standalone release fixture. All effects are local counters. Never ask
;; for a camera image, access the network or connect to a store.
(import (chezscheme) (prefix (moi) m:) (prefix (moi window) win:)
        (prefix (moi database) db:) (prefix (moi files) fs:)
        (prefix (moi permissions) p:) (prefix (moi camera) camera:)
        (prefix (moi documents) doc:) (prefix (moi async) a:))

(define root #f)
(define (check ok) (unless ok (error 'reclamation "unexpected state")))
(define (schema db)
  (db:execute! db "CREATE TABLE effects(kind TEXT PRIMARY KEY, attempts INTEGER)"))
(define (effects db)
  (db:query db "SELECT kind, attempts FROM effects ORDER BY kind"))
(define (status)
  (m:log-line (format "probe permission ~a" (p:status 'camera))))
(define (decode s)
  (unless (string=? s "page=receipt") (error 'reclamation "bad checkpoint"))
  'receipt)
(define (restore)
  (set! root (fs:open-root "reclamation"))
  (status)
  (check (not (doc:read-bytes (doc:from-path "content://org.moi.missing/12"))))
  (let-values ([(page origin) (fs:read-snapshot root "page" decode)])
    (db:with-database root "ledger.db" (list schema)
      (lambda (db)
        (check (= 1 (db:schema-version db)))
        (check (null? (db:query db "SELECT name FROM sqlite_master WHERE name='unfinished'")))
        (if (eq? origin 'missing)
            (begin (check (null? (effects db))) (m:log-line "probe fresh") 'ready)
            (begin
              (check (eq? page 'receipt))
              (check (equal? (effects db) '(#("network" 1) #("purchase" 1) #("save" 1))))
              (m:log-line "probe restored receipt, each operation once")
              'receipt))))))
(define (interrupted db)
  ;; Android will reclaim this process in the middle of the migration.
  (db:execute! db "CREATE TABLE unfinished(x)")
  (db:execute! db "UPDATE effects SET attempts=2")
  (m:log-line "probe open migration")
  (let loop ([n 0])
    (when (> n 1800) (error 'reclamation "reclamation deadline"))
    (sleep (make-time 'time-duration 50000000 0))
    (loop (+ n 1))))
(define (commit report stopped?)
  (db:with-database root "ledger.db" (list schema)
    (lambda (db)
      (db:transaction db (lambda ()
        (for-each (lambda (op)
                    (db:execute! db "INSERT INTO effects VALUES(?,1)" op))
                  '("purchase" "network" "save"))))))
  (fs:write-snapshot! root "page" "page=receipt" decode)
  (db:with-database root "ledger.db" (list schema interrupted) void))
(define (update state event)
  (case (car event)
    [(start) (restore)]
    [(resume) (status) state]
    [(tap)
     (case state
       [(ready) (check (win:orientation! 'landscape)) 'wide]
       [(wide) (check (win:orientation! 'portrait)) 'tall]
       [(tall) (m:with-effects 'writing (a:perform 'write commit))]
       [else state])]
    [(worker) (error 'reclamation "unexpected completion")]
    [else state]))
(m:run 'cold update
  (lambda (state)
    (m:clear (if (eq? state 'receipt) #x214b86 #x16865a))
    (m:log-line (format "probe painted ~a" state))))
