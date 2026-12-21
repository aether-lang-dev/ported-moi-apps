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
(for-each
  (lambda (name)
    (moi "add" (if (option 'source)
                   (absolute (path (option 'source) (cat name "-0.1.0.zip")))
                   (cat name "@0.1.0"))
         "--project" app "--target" platform-name))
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
