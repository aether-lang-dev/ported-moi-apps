(library (test-provider)
  (export check)
  (import (chezscheme))
  (define check (foreign-procedure "test_provider_check" () int)))
