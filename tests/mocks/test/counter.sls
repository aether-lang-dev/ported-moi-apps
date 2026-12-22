(library (test counter)
  (export counter-new counter-count counter-label counter-update)
  (import (chezscheme) (only (moi syntax) defstruct))
  (defstruct counter [count 0] [label 'ready]))
