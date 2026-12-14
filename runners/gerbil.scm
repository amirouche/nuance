;; Check generator header for gerbil; body: runners/generate.scm.
(import (scheme base)
        (scheme read)
        (scheme write)
        (scheme file)
        (scheme process-context))

(define %nuance-prelude
  '((scheme base) (scheme write)
    (rename (scheme process-context)
            (exit %nuance-exit)
            (emergency-exit %nuance-emergency-exit))))

;; Make R7RS error objects readable in reports. Gerbil's exit turns
;; (exit 1) into status 0, and calls the global exit: the harness gets
;; an exit built on emergency-exit instead.
(define %nuance-describe
  '(begin
     (define (%nuance-describe exception)
       (if (error-object? exception)
           (cons (error-object-message exception)
                 (error-object-irritants exception))
           exception))
     (define (exit status)
       (flush-output-port)
       (%nuance-emergency-exit status))))
