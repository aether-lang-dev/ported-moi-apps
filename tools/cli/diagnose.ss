;; Diagnose the same project and archive set that the user will build.
(let* ([d (absolute (option 'project))] [base (read-config d)] [entry (app-entry d)]
       [c (if flavor (flavored-config d base flavor requested "debug") base)]
       [pins (ref c "dependencies" empty)])
  (clear-signing! (ref base "flavors" empty))
  (ensure (file? entry) "Missing main.moi or main.ss in ~a" d)
  (printf "Project ~a (~a)  ~a\nSDK ~a (~a)  ~a\nEntry ~a\n"
          (ref c "name") (ref c "id") (ref c "version" "unversioned")
          (sdk-version root) (if (file? (path d ".moi-version")) "pinned" "unpinned") root entry)
  (printf "Target ~a  flavor ~a  renderer ~a\n" (or requested "unspecified") (or flavor "base") (ref c "renderer" "default"))
  (unless (null? (keys pins))
    (scratch (under root "build/packages") (lambda (tmp) (expand-libraries d pins tmp))))
  (printf "OK      ~a verified project dependencies\n" (length (keys pins))))
