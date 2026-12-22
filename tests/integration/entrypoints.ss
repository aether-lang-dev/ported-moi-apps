;; Never fall back to forwarding scripts, legacy options or a source converter.
(for-each (lambda (file) (expect (file? file) => #f))
  '("moi.ps1" "tools/moi.py" "tools/setup.py" "tools/emulator.py"
    "tools/setup.ps1" "tools/moi.ps1" "tools/emulator.ps1"))
(lacks (text "platforms/android/app/build.gradle") "signingConfig signingConfigs.debug")
(bad "Unknown option" "tools" "verify-apks" "--legacy")
(bad "Unknown command" "migrate")
(bad "Use --option" "doctor" "-HostOnly")
(bad "Unknown option" "doctor" "--hostonly")
(has (moi "-h") "moi check")
(put "bare.ss" "(display 1)")
(bad "explicit (import" "check" (tmp "bare.ss"))
