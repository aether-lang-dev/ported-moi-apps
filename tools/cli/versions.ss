;; Exact identities include build metadata. Only precedence discards it.
(define (numeric? s) (and (chars? s digit?) (or (= (len s) 1) (not (starts? s "0")))))
(define (core-version v) (car (split v "+")))
(define (release-triplet v) (car (split (core-version v) "-")))
(define (prerelease v)
  (let* ([s (core-version v)] [i (find-at s "-")])
    (and i (split (drop s (+ i 1)) "."))))
(define (semver? v)
  (and (string? v)
       (let ([parts (split v "+")] [ns (split (release-triplet v) ".")])
         (and (= (length ns) 3) (for-all numeric? ns)
              (or (null? (cdr parts))
                  (and (= (length parts) 2)
                       (for-all (lambda (p) (token? p "-")) (split (cadr parts) "."))))
              (for-all (lambda (p) (and (token? p "-") (or (not (chars? p digit?)) (numeric? p))))
                       (or (prerelease v) '()))))))
(define (semver! v)
  (ensure (semver? v) "Use a SemVer version such as 1.2.0 or 1.2.0-rc.1. Got ~s" v))
(define (stable? v) (and (semver? v) (not (prerelease v))))
(define (version<? a b)
  ;; Decimal identifiers have no leading zeroes or machine-word limit.
  (define (id<? x y)
    (cond [(not (numeric? x)) (and (not (numeric? y)) (string<? x y))]
          [(not (numeric? y)) #t]
          [(= (len x) (len y)) (string<? x y)]
          [else (< (len x) (len y))]))
  (define (compare xs ys equal?)
    (cond [(null? xs) (or (pair? ys) (equal?))]
          [(null? ys) #f]
          [(string=? (car xs) (car ys)) (compare (cdr xs) (cdr ys) equal?)]
          [else (id<? (car xs) (car ys))]))
  (semver! a) (semver! b)
  (compare (split (release-triplet a) ".") (split (release-triplet b) ".")
    (lambda ()
      (let ([x (prerelease a)] [y (prerelease b)])
        (and x (or (not y) (compare x y (lambda () #f))))))))
(define (next-major v)
  (semver! v)
  (format "~a.0.0" (+ 1 (string->number (car (split v "."))))))
(define (sdk-version dir)
  (define file (path dir "VERSION"))
  (define (legacy)
    ;; Only older installations have a literal Gradle versionName.
    (let* ([host (path dir "platforms/android/app/build.gradle")]
           [gradle (if (file? host) host (path dir "android/app/build.gradle"))]
           [line (and (file? gradle)
                      (find (lambda (l) (starts? (trim l) "versionName '")) (lines gradle)))])
      (and line (cadr (split line "'")))))
  (let ([v (if (file? file) (trim (text file))
               (and (not (file? (path dir "tools/cli/versions.ss"))) (legacy)))])
    (ensure (semver? v) "Missing or invalid SDK version in ~a" file)
    v))
