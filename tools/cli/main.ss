(include "scheme/moi/private/braces.sls")
(include "scheme/moi/private/capabilities.sls")
(include "scheme/moi/json.sls")
(import (moi private braces) (prefix (moi json) json:)
        (prefix (moi private capabilities) capabilities:))
(include "tools/cli/modules.ss")
(define (main)
  (when (memq action '(build package prepare)) (trace "Phase launcher ~a ms" (real-time)))
  (validate-options)
  (let ([src (and input (absolute input))])
    (pin! (case action
            [(docs search info) cwd]
            [(lsp) (absolute (env "MOI_EDITOR_PROJECT" cwd))]
            [(doctor) (and (option 'project) (absolute (option 'project)))]
            [(add update remove release api) (absolute (option 'project cwd))]
            [(fmt lint) (or src cwd)]
            [(check test package build run dev profile migrate deps publish) src]
            [else #f]))
    (configure!)
    (case action
      [(emulator) (load "tools/cli/emulator.ss")]
      [(tools) (load "tools/cli/tasks.ss")]
      [(help) (display (text "tools/cli/help.txt"))]
      [(api)
       (let* ([d (absolute (option 'project cwd))]
              [manifest (path d "moi.json")]
              [pins (cond [(or (option 'project) (file? manifest)) (ref (read-config d) "dependencies" empty)]
                          [else empty])]
              [arg (or output (and (option 'source) (absolute (option 'source))) (option 'query) (option 'filter ""))])
         (when output (no-clobber output) (mkdirs (parent output)))
         (when (option 'source) (ensure (file? arg) "Missing API snapshot ~a" arg))
         ;; Documentation is strictly local. Use the same restored package
         ;; sources and exact digest as hover, never import an app library.
         (putenv "MOI_EDITOR_FLAVOR" "")
         (let ([args (append (list scheme "--libdirs" "scheme" "--script" "tools/editor.ss"
                                  "api" input d arg) (sorted (keys pins)))])
           (if (equal? input "open")
               (let ([url (scratch (under root "build/scratch")
                            (lambda (dir)
                              (let* ([file (path dir "reference")]
                                     [code (wait-job (spawn args file "" 'merged) 1)]
                                     [result (trim (text file))])
                                (ensure (zero? code) "~a" result)
                                result)))])
                 (ensure (and (starts? url "https://moi-meta.github.io/moi/")
                              (not (exists char-whitespace? (string->list url)))) "Unknown reference")
                 (display url) (newline)
                 (unless (option 'dry-run)
                   (cond [windows? (run "rundll32.exe" "url.dll,FileProtocolHandler" url)]
                         [mac? (run "open" url)]
                         [else (run "xdg-open" url)])))
               (exit (apply status args)))))]
      [(docs) (load "tools/cli/docs.ss")]
      [(setup) (install! profile) (printf "Ready ~a\n" sdk)]
      [(doctor) (when (option 'project) (load "tools/cli/diagnose.ss")) (doctor)]
      [(release) (load "tools/cli/release-check.ss")]
      [(upgrade)
       ;; Compare the project pin to this SDK, without delegating to the old one.
       (let* ([d (absolute (option 'project cwd))] [pin (path d ".moi-version")]
              [current (and (file? pin) (trim (text pin)))] [to (sdk-version root)])
         (when current (semver! current))
         (printf "Preview only. No project files will change.\n.moi-version  ~a -> ~a\n" (or current "unpinned") to)
         (when (and current (version<? to current)) (fail "Refusing an SDK downgrade. Run the newer SDK."))
         (printf "Keep a copy of moi.json and ~a before applying. Restore them together to roll back.\n"
                 (if current ".moi-version" "the unpinned project state"))
         (edit-pins d))]
      [(clean) (clean)]
      [(new) (new-project src)]
      [(migrate) (migrate src)]
      [(fmt lint lsp)
       (when (eq? action 'lsp)
         (putenv "MOI_SESSION_PREFIX" mailbox-prefix)
         (putenv "MOI_EDITOR_SDK_VERSION" (sdk-version root)))
       (exit (apply status scheme "--libdirs" "scheme" "--script" "tools/editor.ss" (symbol->string action)
                    (if (eq? action 'lsp) '() (list (or src cwd) (if (option 'check) "check" "write")))))]
      [(info search) (show-registry)]
      [(add update remove) (edit-pins (absolute (option 'project cwd)))]
      [(package publish) (if (or (eq? action 'publish) (equal? package-format "library"))
                             (publish src) (build-command src))]
      [(test) (if (option 'suite) (load "tests/integration.ss") (build-command src))]
      [(check prepare deps build run dev) (build-command src)]
      [(restart stop preview inspect repl profile history motion)
       (if development? (build-command src) (inspect-command))]
      [else (fail "Unknown command ~a" action)])))
