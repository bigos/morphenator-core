;;; all-tests-loader.lisp

(asdf:load-system :morphenator-core :force t)
(asdf:load-system :morphenator-core/tests :force t)

(defun in-repl-p ()
  (or (find-package :swank)
      (find-package :slynk)))

(setf 5am:*on-error* (if (in-repl-p) :debug :backtrace))

(let ((ok (and (5am:run! 'morphenator-core-tests:morphenator-core-suite)
               ;; we can toggle snapshots without editing demo-morphenator-tests.lisp
               (progn
                 (5am:run! 'demo-morphenator-test:demo-morphenator-suite)))))
  (if (in-repl-p)
      (warn "Finished running the tests in REPL (all passed: ~A)" ok)
      (progn
        (warn "Finished running the tests in the terminal, quitting (all passed: ~A)" ok)
        (sb-ext:exit :code (if ok 0 1)))))
