(library (counter)
  (export counter-new counter-count update badge)
  (import (chezscheme) (only (moi syntax) defstruct defevent) (prefix (moi reactive) r:))
  (define badge (r:signal "" 'badge))
  (defstruct counter [count 0])
  (defevent update [state event]
    (on (increment) => (counter-update state [count (+ (counter-count state) 1)]))
    (else => state)))
