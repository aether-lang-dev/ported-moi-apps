;; Only extract the reviewed source archive. Both release suites use the
;; same signed 1.1.0 SHA256SUMS entry and run today's test inputs.
(define prior-zip (and (option 'source) (absolute (option 'source))))
(define prior-sdk
  (if prior-zip
      (begin
        (ensure (equal? (hash-file prior-zip)
                        "766e3fde3d195b40d5587da34e2a1ccb6e7caa0e8b24316e364700efe30fb835")
                "Expected moi-source.zip from v1.1.0")
        "1.1.0")
      (sdk-version root)))
