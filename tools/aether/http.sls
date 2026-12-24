(library (aether http)
  (export fetch response? status headers header body text)
  (import (chezscheme) (aether host))

  ;; tools/aether/http.sls -- moi's HTTP, for the check, which has no network:
  ;; what is fetched is the file in the directory MOI_HTTP named as the last
  ;; part of the address's path, before any ?, with 200; and where there is
  ;; none, 404 and nothing. The method, the address and the status are noted
  ;; (host.sls), the headers never: a key may be among them.
  ;;
  ;; Copyright (c) 2026 Paul Hammant. MIT: see LICENSE at the root of this tree.

  (define-record-type response
    (fields (immutable status status) (immutable headers headers) (immutable body body)))
  (define (header res key)
    (let ([pair (find (lambda (e) (string-ci=? (car e) key)) (headers res))]) (and pair (cdr pair))))
  (define (text res) (utf8->string (body res)))
  (define (named url)
    (let* ([end (let find ([i 0]) (if (or (= i (string-length url)) (char=? #\? (string-ref url i))) i (find (+ i 1))))]
           [start (let find ([i end]) (if (or (zero? i) (char=? #\/ (string-ref url (- i 1)))) i (find (- i 1))))])
      (substring url start end)))
  (define fetch
    (case-lambda
      [(method url) (fetch method url '() #f 15 4194304)]
      [(method url fields) (fetch method url fields #f 15 4194304)]
      [(method url fields data) (fetch method url fields data 15 4194304)]
      [(method url fields data seconds) (fetch method url fields data seconds 4194304)]
      [(method url fields data seconds limit)
       (let* ([dir (getenv "MOI_HTTP")] [name (named url)]
              [path (and dir (not (string=? name "")) (string-append dir "/" name))]
              [found (and path (file-regular? path)
                          (let* ([p (open-file-input-port path)] [bytes (get-bytevector-all p)])
                            (close-port p)
                            (if (eof-object? bytes) (bytevector) bytes)))])
         (fetched! (format "http ~a ~a ~a" method url (if found 200 404)))
         (make-response (if found 200 404) '() (or found (bytevector))))])))
