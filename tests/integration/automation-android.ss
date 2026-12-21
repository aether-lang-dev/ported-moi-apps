(load "tests/device.ss")
(check-fixture-device)
(define passes (if (option 'runs) (bounded 'runs 1 10 #t) 1))
(define app-id (test-id "access"))
(define probe-id (test-id "reader"))
(define app (tmp "app"))
(define platform (path android "platforms/android-35/android.jar"))
(define reader (tmp "reader.apk"))
(define classes (tmp "classes"))
(temporary-android-key!)
(moi "new" app "--name" "Accessibility" "--id" app-id)
(copy "tests/accessibility.moi" (path app "main.moi"))
(define release (built (moi "build" app "--release" "--target" abi)))
;; The disposable reader instruments itself, never a user's app.
(put "AndroidManifest.xml"
  (cat "<manifest xmlns:android=\"http://schemas.android.com/apk/res/android\" package=\"" probe-id "\">"
       "<uses-sdk android:minSdkVersion=\"26\" android:targetSdkVersion=\"35\"/>"
       "<application/><instrumentation android:name=\"org.moi.probe.AccessProbe\" android:targetPackage=\""
       probe-id "\"/></manifest>"))
(mkdirs classes)
(ok (exe (path jdk "bin/javac")) "--release" "8" "-cp" platform "-d" classes "tests/AccessProbe.java")
(ok java "-cp" (path tools "lib/d8.jar") "com.android.tools.r8.D8" "--min-api" "26"
    "--lib" platform "--output" classes (path classes "org/moi/probe/AccessProbe.class")
    (path classes "org/moi/probe/AccessProbe$Condition.class"))
(ok (exe (path tools "aapt2")) "link" "-I" platform "--manifest" (tmp "AndroidManifest.xml") "-o" reader)
(ok (exe (path jdk "bin/jar")) "uf" reader "-C" classes "classes.dex")
(ok java "-jar" (path tools "lib/apksigner.jar") "sign" "--ks" (tmp "test.p12")
    "--ks-pass" "env:MOI_STORE_PASSWORD" reader)
(with-apk probe-id reader
  (lambda ()
    (with-apk app-id release
      (lambda ()
        (do ([i 0 (+ i 1)]) ((= i passes))
          (unless (zero? i) (shell "am" "force-stop" app-id))
          (let ([pid (launch app-id)])
            (await-log (lambda () (app-log pid)) "first frame")
            (has (shell "am" "instrument" "-w" "-e" "app" app-id
                        (cat probe-id "/org.moi.probe.AccessProbe")) "PASS Android accessibility")
            (printf "Accessibility pass ~d of ~d\n" (+ i 1) passes)))))))
