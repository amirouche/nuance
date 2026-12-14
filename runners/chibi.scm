;; Check generator header for chibi-scheme; body: runners/generate.scm.
(import (scheme base)
        (scheme read)
        (scheme write)
        (scheme file)
        (scheme process-context))

(define %nuance-prelude
  '((scheme base) (scheme write) (scheme process-context)))

;; Make R7RS error objects readable in reports.
(define %nuance-describe
  '(define (%nuance-describe exception)
     (if (error-object? exception)
         (cons (error-object-message exception)
               (error-object-irritants exception))
         exception)))
