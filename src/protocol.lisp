(in-package #:app-package-protocol)

(defun host-architecture ()
  "The architecture of this machine, as Debian names it."
  (cond ((uiop:featurep '(:or :x86-64 :amd64 :x64)) "amd64")
        ((uiop:featurep '(:or :arm64 :aarch64)) "arm64")
        (t (string-downcase (machine-type)))))

(defclass package-backend ()
  ((architecture :initarg :architecture :initform (host-architecture)
                 :type string :reader backend-architecture))
  (:documentation "Base class of package backends. ARCHITECTURE is a string
such as \"amd64\" or \"arm64\"; the default is the host's."))

(defgeneric backend-format (backend)
  (:documentation "A keyword naming the package format, e.g. :deb."))

(defgeneric backend-os (backend)
  (:documentation ":linux, :darwin or :windows."))

(defgeneric backend-capabilities (backend)
  (:documentation "The list of feature keywords BACKEND can express."))

(defgeneric role-directory (backend application role)
  (:documentation "The directory of ROLE in the package: /-separated,
relative, ending in / (the empty string is the root)."))

(defgeneric application-problems (application backend)
  (:method-combination append)
  (:documentation "A list of APPLICATION-PROBLEM objects, not signalled."))

(defgeneric unsupported-features (application backend)
  (:documentation "A list of UNSUPPORTED-FEATURE objects, not signalled."))

(defgeneric validate-application (application backend)
  (:documentation "Warn each unsupported feature, signal INVALID-APPLICATION
when there are problems (restart CONTINUE returns NIL); else T."))

(defgeneric stage-application (application backend)
  (:documentation "A fresh INSTALL-TREE holding the package's files."))

(defgeneric package-file-name (application backend)
  (:documentation "The file name of the package."))

(defgeneric build-package (application backend &key output-directory overwrite)
  (:documentation "Write the package; return a PACKAGE-RESULT. A backend defines
the primary method. The :AROUND method on PACKAGE-BACKEND validates APPLICATION,
creates OUTPUT-DIRECTORY (default: the current directory) and signals
PACKAGE-EXISTS (restart CONTINUE: replace) for an existing file unless OVERWRITE is
true. The primary method gets OUTPUT-DIRECTORY as a directory pathname."))

(defgeneric sign-package (result backend signing &key store)
  (:documentation "Sign a built package. Not built in the first slice."))
