(defsystem "morphenator-core"
  :version "0.1.0"
  :author "Jacek Podkanski <https://github.com/bigos>"
  :license "Unlicense"
  :homepage "https://github.com/bigos/morphenator-core"
  :description "Headless Cairo drawing, color, host protocol, and snapshot foundation for Morphic."
  :depends-on (#:cl-cairo2
               #:defclass-std
               #:uiop)
  :pathname "src/"
  :serial t
  :components ((:file "packages")
               (:file "color")
               (:file "host")
               (:file "snapshot"))
  :in-order-to ((test-op (test-op "morphenator-core/tests"))))

(asdf:defsystem "morphenator-core/tests"
  :description "Test suite for morphenator-core"
  :depends-on (#:morphenator-core
               #:fiveam)
  :pathname "tests/"
  :serial t
  :components ((:file "package")
               (:file "snapshot-tests"))
  :perform (test-op (op c)
                    (unless (uiop:symbol-call :morphenator-core-tests :run-the-tests)
                      (error "morphenator-core tests failed"))))
