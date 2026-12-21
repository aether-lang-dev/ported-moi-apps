;; Bind companion files and effective public settings to this build, even
;; when APK and bundle outputs share a folder. Never persist signing inputs.
(define (release-config-hash)
  (digest (string->utf8
    (json:stringify (with (with config "version" version) "versionCode" (cfg "versionCode" 1))))))
(define (release-identity)
  (obj '("schema" . 1) (cons "sdk" (sdk-version root))
       (cons "id" (cfg "id")) (cons "version" version)
       (cons "versionCode" (cfg "versionCode" 1))
       (cons "flavor" (or flavor 'null)) (cons "target" target)
       (cons "configuration" (release-config-hash))))
(define (record-release file companions permissions)
  (let* ([data (with (release-identity) "sha256" (hash-file file))]
         [data (if desktop? data (with data "minified" (android-minify?)))]
         [data (with data "requestedPermissions" (list->vector permissions))]
         [data (with data "companions"
                 (apply obj (map (lambda (p) (cons (leaf p) (hash-file p))) companions)))])
    (publish-bytes (cat file ".moi-release.json")
                   (string->utf8 (cat (json:stringify data) "\n")))))
