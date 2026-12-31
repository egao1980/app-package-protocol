(defsystem "app-package-protocol"
  :version "0.1.0"
  :description "Describe a Common Lisp application once and package it for an OS: files by role, icons, desktop entries, services; one backend per package format"
  :author "Nikolai Matiushev"
  :license "MIT"
  :depends-on ("compression-protocol" "crypto-protocol/digest" "image-protocol" "secrets-protocol/store" "cl-stack-pathlib")
  :pathname "src"
  :serial t
  :components ((:file "package")
               (:file "protocol"))
  :in-order-to ((test-op (test-op "app-package-protocol/tests"))))

(defsystem "app-package-protocol/runtime"
  :description "What a packaged application loads to find its installed directories"
  :license "MIT"
  :pathname "src"
  :components ((:file "runtime")))

(defsystem "app-package-protocol/bundle"
  :description "Build the executable with cl-repo bundle, through process-protocol"
  :license "MIT"
  :depends-on ("app-package-protocol" "process-protocol")
  :pathname "src"
  :components ((:file "bundle")))

(defsystem "app-package-protocol/tests"
  :depends-on ("app-package-protocol"
               "app-package-protocol/runtime"
               "app-package-protocol/bundle"
               "compression-backend-chipz"
               "image-backend-lisp"
               "process-backend-uiop"
               (:version "rove" "0.15.1")
               (:version "rove-fixtures" "0.1.2"))
  :pathname "tests"
  :serial t
  :components ((:file "package")
               (:file "description-test")
               (:file "features-test")
               (:file "tree-test")
               (:file "stage-test")
               (:file "build-test")
               (:file "runtime-test")
               (:file "bundle-test"))
  :perform (test-op (o c)
             (unless (symbol-call :rove :run c)
               (error "Tests failed: ~A" (component-name c)))))
