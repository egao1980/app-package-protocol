(defsystem "app-package-protocol"
  :version "0.3.0"
  :description "Describe a Common Lisp application once and package it for an OS: files by role, icons, desktop entries, services; one backend per package format"
  :author "Nikolai Matiushev"
  :license "MIT"
  :depends-on ((:version "compression-protocol" "0.16.1")
               (:version "crypto-protocol/digest" "0.12.0")
               (:version "image-protocol" "0.4.1")
               (:version "secrets-protocol/store" "0.2.0")
               (:version "cl-stack-pathlib" "0.30.1"))
  :pathname "src"
  :serial t
  :components ((:file "package")
               (:file "protocol")
               (:file "conditions")
               (:file "description")
               (:file "icons")
               (:file "features")
               (:file "tree")
               (:file "stage")
               (:file "manifest")
               (:file "validate")
               (:file "build"))
  :in-order-to ((test-op (test-op "app-package-protocol/tests"))))

(defsystem "app-package-protocol/runtime"
  :version "0.3.0"
  :description "What a packaged application loads to find its installed directories"
  :license "MIT"
  :pathname "src"
  :components ((:file "runtime")))

(defsystem "app-package-protocol/bundle"
  :version "0.3.0"
  :description "Build the program with cl-repo bundle, through process-protocol"
  :license "MIT"
  :depends-on ("app-package-protocol"
               (:version "process-protocol" "0.20.0"))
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
               (:file "manifest-test")
               (:file "bundle-test"))
  :perform (test-op (o c)
             (unless (symbol-call :rove :run c)
               (error "Tests failed: ~A" (component-name c)))))
