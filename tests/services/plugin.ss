(import (chezscheme) (only (moi test) expect) (probe) (test-plugin)
        (only (moi-swatches) ramp hex-color))

;; The local fixture and the native dependency of a Scheme library must both
;; register their functions, even though neither exports a provider table.
(run-probe (lambda ()
  (expect (answer 40) => 42)
  (expect (hex-color (list-ref (ramp 165) 2)) => "#58E8C4")))
