(library (aether documents)
  (export open! save! folder! selection)
  (import (chezscheme) (except (moi documents) open! save! folder! selection) (aether host))

  ;; tools/aether/documents.sls -- moi's documents, their dialogs answered by
  ;; the check (host.sls)
  ;;
  ;; Copyright (c) 2026 Paul Hammant. MIT: see LICENSE at the root of this tree.

  (export (import (except (moi documents) open! save! folder! selection)))

  (define open!
    (case-lambda
      [() (open! '() #f)]
      [(types) (open! types #f)]
      [(types many?)
       (ask! (string-append (if many? "open-many " "open ")
               (if (null? types) "" (fold-left (lambda (s x) (string-append s ";" x)) (car types) (cdr types)))))]))
  (define (save! suggested) (ask! (string-append "save " suggested)))
  (define (folder!) (ask! "folder"))
  (define (selection) (take-answer!)))
