(defsystem "app-package-protocol"
  :version "0.1.0"
  :description "Describe a Common Lisp application once and package it for an OS: files by role, icons, desktop entries, services; one backend per package format"
  :author "Nikolai Matiushev"
  :license "MIT"
  :depends-on ()
  :pathname "src"
  :serial t
  :components ((:file "package")
               (:file "conditions")
               (:file "protocol")
               (:file "memory"))
  :in-order-to ((test-op (test-op "app-package-protocol/tests"))))

(defsystem "app-package-protocol/tests"
  :depends-on ("app-package-protocol" "rove")
  :pathname "tests"
  :serial t
  :components ((:file "package")
               (:file "main"))
  :perform (test-op (o c)
             (unless (symbol-call :rove :run c)
               (error "Tests failed: ~A" (component-name c)))))
