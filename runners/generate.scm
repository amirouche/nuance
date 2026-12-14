;; Check generator, shared body. runners/SCHEME.scm comes first and
;; provides the imports, plus:
;;   %nuance-prelude   the import sets the generated program starts with
;;   %nuance-describe  a definition of (%nuance-describe exception),
;;                     returning something readable to `write`
;;
;; Input, from environment variables rather than arguments, which not
;; every Scheme can pass to a program:
;;   NUANCE_CHECK_LABEL      shown in the report, e.g. chibi@stable
;;   NUANCE_CHECK_LIBRARIES  file holding .sld paths as Scheme strings
;;   NUANCE_CHECK_OUTPUT     where to write the program; runners/harness.scm
;;                           is appended to it afterwards
;;
;; Every define-library export whose name starts with ~check- is a
;; check: a thunk that fails by raising, or by returning #f.

(define (%nuance-filter keep? objects)
  (let loop ((objects objects) (out '()))
    (cond ((null? objects) (reverse out))
          ((keep? (car objects)) (loop (cdr objects) (cons (car objects) out)))
          (else (loop (cdr objects) out)))))

(define (%nuance-check-name? object)
  (and (symbol? object)
       (let ((name (symbol->string object)))
         (and (>= (string-length name) 7)
              (string=? "~check-" (substring name 0 7))))))

;; The external name of an export spec: NAME or (rename INTERNAL NAME).
(define (%nuance-export-name spec)
  (cond ((symbol? spec) spec)
        ((and (pair? spec) (eq? (car spec) 'rename)
              (pair? (cdr spec)) (pair? (cddr spec)))
         (car (cddr spec)))
        (else #f)))

(define (%nuance-library-checks form)
  (let loop ((declarations (cddr form)) (out '()))
    (cond ((null? declarations) out)
          ((and (pair? (car declarations)) (eq? (car (car declarations)) 'export))
           (loop (cdr declarations)
                 (append out
                         (%nuance-filter %nuance-check-name?
                                         (map %nuance-export-name
                                              (cdr (car declarations)))))))
          (else (loop (cdr declarations) out)))))

(define (%nuance-read-all filename)
  (call-with-input-file filename
    (lambda (port)
      (let loop ((out '()))
        (let ((form (read port)))
          (if (eof-object? form)
              (reverse out)
              (loop (cons form out))))))))

(define (%nuance-library? form)
  (and (pair? form)
       (eq? (car form) 'define-library)
       (pair? (cdr form))
       (pair? (cddr form))))

;; ((NAME CHECK ...) ...) for every library that exports checks.
(define (%nuance-collect filenames)
  (let loop ((forms (apply append (map %nuance-read-all filenames)))
             (out '()))
    (cond ((null? forms) (reverse out))
          ((%nuance-library? (car forms))
           (let ((checks (%nuance-library-checks (car forms))))
             (loop (cdr forms)
                   (if (null? checks)
                       out
                       (cons (cons (cadr (car forms)) checks) out)))))
          (else (loop (cdr forms) out)))))

(define (%nuance-prefixed index name)
  (string->symbol
   (string-append "%nuance-" (number->string index) "-" (symbol->string name))))

(define (%nuance-generate label libraries)
  (let loop ((libraries libraries) (index 0) (imports '()) (checks '()))
    (if (null? libraries)
        (list
         ;; A single import form: R6RS programs (Chez) allow only one.
         (cons 'import (append %nuance-prelude (reverse imports)))
         %nuance-describe
         (list 'define '%nuance-scheme label)
         (list 'define '%nuance-checks (cons 'list (reverse checks))))
        (let* ((name (car (car libraries)))
               (names (cdr (car libraries)))
               (prefix (string->symbol
                        (string-append "%nuance-" (number->string index) "-"))))
          (loop (cdr libraries)
                (+ index 1)
                ;; No (only ...): chibi rejects it on renamed exports.
                (cons (list 'prefix name prefix) imports)
                (append (reverse
                         (map (lambda (check)
                                (list 'list
                                      (list 'quote name)
                                      (list 'quote check)
                                      (%nuance-prefixed index check)))
                              names))
                        checks))))))

(let* ((label (get-environment-variable "NUANCE_CHECK_LABEL"))
       (filenames (%nuance-read-all
                   (get-environment-variable "NUANCE_CHECK_LIBRARIES")))
       (output (get-environment-variable "NUANCE_CHECK_OUTPUT")))
  (call-with-output-file output
    (lambda (port)
      (for-each (lambda (form) (write form port) (newline port))
                (%nuance-generate label (%nuance-collect filenames))))))
