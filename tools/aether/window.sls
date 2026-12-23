(library (aether window)
  (export open! close! paint!)
  (import (chezscheme) (prefix (only (moi window) open! close! paint!) his:) (except (moi window) open! close! paint!) (aether host))

  ;; tools/aether/window.sls -- moi's windows, a second one opened, painted and
  ;; closed by his own host, and what is painted in it noted (host.sls)
  ;;
  ;; Copyright (c) 2026 Paul Hammant. MIT: see LICENSE at the root of this tree.

  (export (import (except (moi window) open! close! paint!)))

  (define (open! title width height)
    (let ([id (his:open! title width height)])
      (when id (opened! id title width height))
      id))
  (define (close! id) (let ([closed? (his:close! id)]) (when closed? (closed! id)) closed?))
  (define (paint! id color draw)
    (parameterize ([painting (list (format "paint ~a" color))])
      (let ([ok (his:paint! id color draw)])
        (painted! id (reverse (painting)))
        ok))))
