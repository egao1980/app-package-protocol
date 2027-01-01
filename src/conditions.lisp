(in-package #:app-package-protocol)

;;; Every error is an APP-PACKAGE-ERROR. UNSUPPORTED-FEATURE is a warning: the
;;; package can be built, without that feature.

(defun format-label (backend)
  "BACKEND's format in lower case, for reports."
  (string-downcase (backend-format backend)))

(define-condition app-package-error (error)
  ()
  (:documentation "Root of the errors of app-package-protocol."))

(define-condition application-problem (app-package-error)
  ((kind :initarg :kind :reader problem-kind)
   (subject :initarg :subject :reader problem-subject)
   (message :initarg :message :reader problem-message))
  (:report (lambda (condition stream)
             (format stream "~(~A~) (~A): ~A"
                     (problem-kind condition)
                     (subject-label (problem-subject condition))
                     (problem-message condition))))
  (:documentation "One reason why an application cannot be packaged. KIND is a
keyword, SUBJECT the offending object, MESSAGE a sentence. APPLICATION-PROBLEMS
returns these; INVALID-APPLICATION holds them."))

(define-condition invalid-application (app-package-error)
  ((problems :initarg :problems :reader invalid-application-problems)
   (application :initarg :application :reader invalid-application-application)
   (backend :initarg :backend :reader invalid-application-backend))
  (:report (lambda (condition stream)
             (format stream "Cannot package ~A as ~A:~{~%  ~A~}"
                     (application-name (invalid-application-application condition))
                     (format-label (invalid-application-backend condition))
                     (invalid-application-problems condition))))
  (:documentation "The application has PROBLEMS, a list of APPLICATION-PROBLEM.
Restart CONTINUE: go on anyway."))

(define-condition unsupported-feature (warning)
  ((name :initarg :name :reader unsupported-feature-name)
   (subject :initarg :subject :reader unsupported-feature-subject)
   (backend :initarg :backend :reader unsupported-feature-backend)
   (reason :initarg :reason :reader unsupported-feature-reason))
  (:report (lambda (condition stream)
             (format stream "~(~A~) of ~A is left out of the ~A package: ~A"
                     (unsupported-feature-name condition)
                     (subject-label (unsupported-feature-subject condition))
                     (format-label (unsupported-feature-backend condition))
                     (unsupported-feature-reason condition))))
  (:documentation "The description uses the feature NAME, which BACKEND cannot
express. Restart MUFFLE-WARNING, as for any warning."))

(define-condition tree-path-error (app-package-error)
  ((path :initarg :path :reader tree-path-error-path))
  (:documentation "An install tree refused PATH."))

(define-condition invalid-tree-path (tree-path-error)
  ()
  (:report (lambda (condition stream)
             (format stream "~S is not a relative, /-separated path without ~
                             empty, . or .. segments"
                     (tree-path-error-path condition))))
  (:documentation "PATH is absolute, or has a backslash or an empty, . or ..
segment."))

(define-condition duplicate-tree-path (tree-path-error)
  ()
  (:report (lambda (condition stream)
             (format stream "~S is already in the install tree"
                     (tree-path-error-path condition))))
  (:documentation "PATH is taken. Restart CONTINUE: the new entry replaces the old
one, and what an old directory held."))

(define-condition missing-payload-source (app-package-error)
  ((payload :initarg :payload :reader missing-payload-source-payload)
   (source :initarg :source :reader missing-payload-source-source)
   (application :initarg :application
                :reader missing-payload-source-application)
   (backend :initarg :backend :reader missing-payload-source-backend))
  (:report (lambda (condition stream)
             (format stream "~A as ~A: the source ~A of ~A does not exist"
                     (application-name
                      (missing-payload-source-application condition))
                     (format-label (missing-payload-source-backend condition))
                     (missing-payload-source-source condition)
                     (subject-label (missing-payload-source-payload condition)))))
  (:documentation "A payload's source does not exist. Restarts USE-VALUE: stage
another source; CONTINUE: leave the payload out."))

(define-condition package-exists (app-package-error)
  ((path :initarg :path :reader package-exists-path)
   (application :initarg :application :reader package-exists-application)
   (backend :initarg :backend :reader package-exists-backend))
  (:report (lambda (condition stream)
             (format stream "The ~A package of ~A exists already: ~A"
                     (format-label (package-exists-backend condition))
                     (application-name (package-exists-application condition))
                     (package-exists-path condition))))
  (:documentation "BUILD-PACKAGE would replace PATH. Restart CONTINUE: replace
it."))

(define-condition package-unsupported-operation (app-package-error)
  ((name :initarg :name :reader unsupported-operation-name)
   (backend :initarg :backend :reader unsupported-operation-backend))
  (:report (lambda (condition stream)
             (format stream "The ~A backend does not support ~(~A~)"
                     (format-label (unsupported-operation-backend condition))
                     (unsupported-operation-name condition))))
  (:documentation "BACKEND has no operation NAME (a keyword such as :sign)."))

(define-condition bundle-failed (app-package-error)
  ((command :initarg :command :reader bundle-failed-command)
   (exit-code :initarg :exit-code :reader bundle-failed-exit-code)
   (output :initarg :output :reader bundle-failed-output))
  (:report (lambda (condition stream)
             (let ((command (bundle-failed-command condition))
                   (exit-code (bundle-failed-exit-code condition)))
               (format stream "~{~A~^ ~} ~:[could not be started~;~:*failed with ~
                               exit code ~D~]:~%~A"
                       command exit-code (bundle-failed-output condition))
               ;; cl-repo exits with 2 for an option it does not know.
               (when (eql 2 exit-code)
                 (loop for (option version) in '(("--gui" "0.57.0")
                                                 ("--target" "0.59.0"))
                       when (member option command :test #'string=)
                         do (format stream "~&~A needs cl-repo ~A or later."
                                    option version))))))
  (:documentation "COMMAND (a list) failed; EXIT-CODE is NIL when it could not be
started. OUTPUT is what it printed, or why it did not start. Restarts RETRY and
USE-VALUE (a directory that already holds the bundle)."))

(define-condition invalid-bundle-manifest (app-package-error)
  ((path :initarg :path :reader invalid-bundle-manifest-path)
   (reason :initarg :reason :reader invalid-bundle-manifest-reason))
  (:report (lambda (condition stream)
             (format stream "~A is not a bundle manifest that can be used: ~A"
                     (uiop:native-namestring (invalid-bundle-manifest-path condition))
                     (invalid-bundle-manifest-reason condition))))
  (:documentation "The file PATH, a bundle's bundle.sexp, cannot be read or has a
format this version does not know; REASON says which."))
