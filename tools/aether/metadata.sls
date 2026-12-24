(library (aether metadata)
  (export directory-entries display-name media-tags cover-art cover-rgba)
  (import (chezscheme) (only (aether player) last-part))

  ;; tools/aether/metadata.sls -- moi-metadata, for the check: a folder is
  ;; listed as it is, in the order of its names, and a file's tags are made up
  ;; from its name, the same on every machine. No file has a cover.
  ;;
  ;; Copyright (c) 2026 Paul Hammant. MIT: see LICENSE at the root of this tree.

  ;; (folder? path name version) each, a file's version "v1" and a folder's #f;
  ;; #f where the folder can not be read
  (define (directory-entries dir how)
    (guard (e [else #f])
      (map (lambda (name)
             (let* ([path (string-append dir "/" name)] [dir? (file-directory? path)])
               (list dir? path name (if dir? #f "v1"))))
           (list-sort string<? (directory-list dir)))))
  (define (display-name path) (last-part path))
  (define (stem name)
    (let loop ([i (- (string-length name) 1)])
      (cond [(<= i 0) name] [(char=? #\. (string-ref name i)) (substring name 0 i)] [else (loop (- i 1))])))
  ;; title, artist, album and seconds, or #f of a file that is not there
  (define (media-tags path)
    (and (file-regular? path)
         (let* ([name (last-part path)] [s (stem name)])
           (cond [(string=? s "0") (list "First Light" "Ada" "Dawn" 135)]
                 [(string=? s "1") (list "Second Wind" "Ada" "Dawn" 135)]
                 [(string=? s "2") (list "Third Rail" "Brook" "Dusk" 135)]
                 [else (list "" "" "" (+ 60 (* 15 (string-length name))))]))))
  (define (cover-art path side) #f)
  (define (cover-rgba path side) #f))
