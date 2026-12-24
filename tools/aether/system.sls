(library (aether system)
  (export platform)
  (import (chezscheme) (prefix (only (moi system) platform) his:) (except (moi system) platform))

  ;; tools/aether/system.sls -- moi's system, but that the platform is the one
  ;; MOI_PLATFORM names, where it names one: an app that draws its own window
  ;; buttons anywhere but on macOS is then seen with them
  ;;
  ;; Copyright (c) 2026 Paul Hammant. MIT: see LICENSE at the root of this tree.

  (export (import (except (moi system) platform)))

  (define (platform)
    (let ([told (getenv "MOI_PLATFORM")])
      (if (and told (not (string=? told ""))) (string->symbol told) (his:platform)))))
