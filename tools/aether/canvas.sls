(library (aether canvas)
  (export label)
  (import (chezscheme) (prefix (only (moi canvas) label) his:) (except (moi canvas) label) (aether host))

  ;; tools/aether/canvas.sls -- moi's canvas, whose labels in a second window
  ;; are noted as they are drawn (host.sls)
  ;;
  ;; Copyright (c) 2026 Paul Hammant. MIT: see LICENSE at the root of this tree.

  (export (import (except (moi canvas) label)))

  (define (label x y size color text . rest)
    (when (painting) (painting (cons (list 'label x y size color text) (painting))))
    (apply his:label x y size color text rest)))
