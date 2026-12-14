#!r7rs
(define-library (nuance base)
  (export display newline command-line
          ~check-nuance-base-000
          ~check-nuance-base-001
          ~check-nuance-base-002
          magic-number)
  (import (scheme base)
          (scheme write)
          (scheme process-context))

  (include "body.scm"))
