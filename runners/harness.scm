;; Appended to the program written by runners/generate.scm, which
;; defines %nuance-scheme and %nuance-checks: a list of
;; (LIBRARY NAME THUNK). Portable across R7RS and R6RS (Chez).

(define %nuance-passed 0)
(define %nuance-failed 0)

(define (%nuance-run check)
  (let* ((library (car check))
         (name (cadr check))
         (thunk (car (cddr check)))
         ;; #t, or why it failed: (raised OBJECT) or (returned #f).
         (result (guard (exception
                         (#t (list "raised" (%nuance-describe exception))))
                   (if (thunk) #t (list "returned" #f))))
         (ok (eq? result #t)))
    (if ok
        (set! %nuance-passed (+ %nuance-passed 1))
        (set! %nuance-failed (+ %nuance-failed 1)))
    (display (if ok "PASS " "FAIL "))
    (write library)
    (display " ")
    (write name)
    (newline)
    (unless ok
      (display "     ")
      (display (car result))
      (display ": ")
      (write (cadr result))
      (newline))))

(display "* ")
(display %nuance-scheme)
(newline)
(for-each %nuance-run %nuance-checks)
(when (null? %nuance-checks)
  (display "FAIL no ~check- exports found")
  (newline))
(display "  ")
(display %nuance-passed)
(display " passed, ")
(display %nuance-failed)
(display " failed")
(newline)
(exit (if (and (= %nuance-failed 0) (> %nuance-passed 0)) 0 1))
