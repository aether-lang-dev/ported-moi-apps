;; Install two independent packages into one disposable release app.
;; Restart the same binary to rule out accidentally testing a memory cache.
(load "tests/probe-release.ss")
(copy "tests/services/credential-check.sls" (path app "credential-check.sls"))
(save (path app "main.moi")
  (format "(import
  moi
  (open credential-check))

(defevent update [model event]
  (on :start [] => (moi/log-line (check-credentials ~s)) model)
  (on :tap [x y] => (+ model 1))
  (else => model))
(moi/run 0 update (fn [model] (moi/clear #x202629)))" id))
;; Use the reviewed SDK 2 coordinates for both online and local probes.
(define pins (array (read-json "tests/fixtures/packages-200-beta1.json") "packages"))
(for-each
  (lambda (name)
    (let* ([pin (find (lambda (p) (equal? (ref p "name") name)) pins)]
           [version (ref pin "version")])
      (moi "add" (if (option 'source)
                     (absolute (path (option 'source) (cat name "-" version ".zip")))
                     (cat name "@" version))
           "--project" app "--target" platform-name)
      (expect (at (read-json (path app "moi.json")) "dependencies" name "sha256")
              => (ref pin "sha256"))))
  '("moi-crypto" "moi-secure-storage"))
(define package (built (moi "build" app "--release" "--target" platform-name)))
(define created "PASS credentials created")
(define reopened "PASS credentials reopened")
(if mobile?
    (begin
      (lacks (aapt "badging" package) "application-debuggable")
      (lacks (aapt "permissions" package) "android.permission.INTERNET" "android.permission.WRITE_EXTERNAL_STORAGE")
      (when serial
        (with-apk id package
          (lambda ()
            (let ([pid (launch id)]) (await-log (lambda () (app-log pid)) created))
            (shell "am" "force-stop" id)
            (let ([pid (launch id)]) (await-log (lambda () (app-log pid)) reopened))))))
    (begin
      (desktop-probe package (lambda (_) (void)) created)
      (desktop-probe package (lambda (_) (void)) reopened)))
