(defpackage #:morphenator-core-tests
  (:use #:cl #:fiveam #:morphenator-core)
  (:export #:run-the-tests
           #:morphenator-core-suite))

(in-package #:morphenator-core-tests)

(def-suite morphenator-core-suite
  :description "Test suite for morphenator-core.")

(defun run-the-tests ()
  (run! 'morphenator-core-suite))
