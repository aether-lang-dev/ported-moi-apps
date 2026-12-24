(library (aether system)
  (export platform high-contrast? text-scale)
  (import (chezscheme) (prefix (only (moi system) platform) his:) (except (moi system) platform high-contrast? text-scale))

  ;; tools/aether/system.sls -- moi's system, but that the platform is the one
  ;; MOI_PLATFORM names, where it names one: an app that draws its own window
  ;; buttons anywhere but on macOS is then seen with them. And what the user
  ;; has asked of the system, more contrast and larger type, is what the check
  ;; says, MOI_CONTRAST=1 and MOI_TEXT_SCALE=1.5, and not what this machine's
  ;; settings are: no and 1 where it says nothing. The port is told the same.
  ;;
  ;; Copyright (c) 2026 Paul Hammant. MIT: see LICENSE at the root of this tree.

  (export (import (except (moi system) platform high-contrast? text-scale)))

  (define (platform)
    (let ([told (getenv "MOI_PLATFORM")])
      (if (and told (not (string=? told ""))) (string->symbol told) (his:platform))))
  (define (high-contrast?)
    (let ([told (getenv "MOI_CONTRAST")])
      (and told (not (string=? told "")) (not (string=? told "0")))))
  (define (text-scale)
    (let* ([told (getenv "MOI_TEXT_SCALE")] [n (and told (string->number told))])
      (if (and n (real? n) (> n 0)) (inexact n) 1.0))))
