(load "tests/alpha-packages.ss")
(unless (or (option 'source) (option 'registry))
  (stage-alpha-packages! '("moi-csv" "moi-datetime" "moi-pdf")))
;; Measure the complete cost of each pin, including its license notice.
(load "tests/probe-release.ss")
(define packages '("moi-csv" "moi-datetime" "moi-pdf"))
(define original (text (path app "moi.json")))
(define (install name)
  (moi "add" (if (option 'source)
                 (absolute (path (option 'source) (cat name "-0.3.0.zip")))
                 (cat name "@0.3.0" (if (option 'registry) "" "+alpha-probe")))
       "--project" app "--target" platform-name))

(define (program selected)
  (define (using name text) (if (member name selected) text ""))
  (string-append
    "(import moi (open moi/test) "
    (using "moi-csv" "moi-csv:csv ")
    (using "moi-datetime" "moi-datetime:dt moi-datetime/zones:zones ")
    (using "moi-pdf" "moi-pdf:pdf moi-pdf/bundled:fonts ")
    ")\n"
    (using "moi-csv"
      "(def next (csv/reader (open-string-input-port \"1710892800,ورودی,12.5\\r\\n\")))
(def record (next))
(expect (eof-object? (next)))
(expect record => '(\"1710892800\" \"ورودی\" \"12.5\"))\n")
    (using "moi-datetime"
      (cat "(def local (dt/local-date (zones/open \"Asia/Tehran\") "
           (if (member "moi-csv" selected) "(string->number (car record))" "1710892800")
           " :jalali))
(def stamp (dt/format-date local :fa))
(expect stamp => \"۱۴۰۳/۰۱/۰۱\")\n"))
    (using "moi-pdf"
      (cat "(def font (fonts/load-font))\n(def rows "
           (if (member "moi-csv" selected) "(list (cons stamp (cdr record)))" "'((\"2024\" \"ورودی\" \"12.5\"))")
           ")
(defn read-row []
  (and (pair? rows) (let [row (car rows)] (set! rows (cdr rows)) row)))
(let-values [[port data] (open-bytevector-output-port)]
  (expect (pdf/write-report port font \"Readings\" '(\"Date\" \"Probe\" \"Volts\") read-row) => 1)
  (expect (> (bytevector-length (data)) 120000)))\n"))
    "(moi/log-line \"PASS measurement report\")
(defevent update [model event]
  (on :tap [x y] => (+ model 1))
  (else => model))
(moi/run 0 update (fn [model] (moi/clear #x202629)))"))

(define baseline #f)
(define (exercise selected)
  (save (path app "moi.json") original)
  (for-each install selected)
  (save (path app "main.moi") (program selected))
  (let* ([file (built (moi "build" app "--release" "--target" platform-name))]
         [names (if (or mobile? windows?) (entries file) '())]
         [length (size file)])
    (define (present? suffix) (and (exists (lambda (s) (ends? s suffix)) names) #t))
    (unless baseline (set! baseline length))
    (printf "REPORT ~a ~s ~a bytes (delta ~a)\n" platform-name selected length (- length baseline))
    (flush-output-port)
    (when mobile? (lacks (aapt "badging" file) "application-debuggable"))
    (when (or mobile? windows?)
      (let ([notice (find (lambda (s) (ends? s "NOTICES.txt")) names)])
        (ensure notice "Missing package notices")
        (let ([lines (split (replace (utf8->string (entry-bytes file notice)) "\r" "") "\n")])
          (for-each (lambda (name)
            (expect (and (member name lines) #t) => (and (member name selected) #t))) packages)
          (when (member "moi-pdf" selected)
            (has (join lines "\n") "SIL OPEN FONT LICENSE"))))
      (expect (present? "packages/moi-datetime/zones.bin") => (and (member "moi-datetime" selected) #t))
      (for-each (lambda (name)
        (expect (present? (cat "packages/moi-pdf/" name)) => (and (member "moi-pdf" selected) #t)))
        '("vazirmatn.ttf" "metrics.bin")))
    (probe-release file (lambda (binary) (ensure (> (bytevector-length binary) 0) "Empty executable"))
                   "PASS measurement report")))
(for-each exercise (append '(()) (map list packages) (list packages)))
