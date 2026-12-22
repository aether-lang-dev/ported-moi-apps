;; Only extract archives whose digests match reviewed, signed release manifests.
(define prior-zip (and (option 'source) (absolute (option 'source))))
(define prior-sdk
  (if prior-zip
      (let ([sha (hash-file prior-zip)])
        (cond [(equal? sha "766e3fde3d195b40d5587da34e2a1ccb6e7caa0e8b24316e364700efe30fb835") "1.1.0"]
              [(equal? sha "29c42db47b679438f9878e93bd0efde493662acd23ed784787f42b7a3ab0e43e") "2.0.0-rc.1"]
              [else (fail "Expected moi-source.zip from v1.1.0 or v2.0.0-rc.1")]))
      (sdk-version root)))
