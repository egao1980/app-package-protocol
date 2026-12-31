(defpackage #:app-package-runtime
  (:use #:cl)
  (:export #:*layout-directory* #:installed-p #:layout #:role-directory
           #:resource-path))

(in-package #:app-package-runtime)

;;; Contract skeleton: system app-package-protocol/runtime. It depends on
;;; ASDF/UIOP only, so a packaged application can load it alone.

(defvar *layout-directory* nil
  "NIL: the directory of the running executable. Else the directory that
holds app-package.sexp.")
