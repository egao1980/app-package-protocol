(defpackage #:app-package-runtime
  (:use #:cl)
  (:export #:*layout-directory* #:installed-p #:layout #:role-directory
           #:resource-path))

(in-package #:app-package-runtime)

(defvar *layout-directory* nil
  "NIL: the directory of the running executable. Else the directory that
holds app-package.sexp.")

;;; What a packaged application loads to find its installed directories. ASDF/UIOP
;;; only: it must not pull in the packaging code.

(defun executable-directory ()
  "The directory of the running executable, symbolic links followed."
  (let* ((name #+sbcl sb-ext:*runtime-pathname* #-sbcl (uiop:argv0))
         (path (if (stringp name) (uiop:parse-native-namestring name) name)))
    (when path
      (uiop:pathname-directory-pathname (or (uiop:truename* path) path)))))

(defun layout-directory ()
  "The absolute directory that should hold the layout file, or NIL."
  (let ((directory (or *layout-directory* (executable-directory))))
    (when directory
      (uiop:ensure-absolute-pathname (uiop:ensure-directory-pathname directory)
                                     #'uiop:getcwd))))

(defun layout-file ()
  "The layout file, or NIL when there is none."
  (let ((directory (layout-directory)))
    (when directory
      (uiop:file-exists-p (merge-pathnames "app-package.sexp" directory)))))

(defun installed-p ()
  "True when the application runs from a package: its layout file is there."
  (and (layout-file) t))

(defun layout ()
  "The layout, a plist of :NAME, :VERSION, :FORMAT and :ROLES, or NIL when not
installed."
  (let ((file (layout-file)))
    ;; SAFE-READ-FILE-FORM reads with *READ-EVAL* NIL.
    (when file
      (uiop:safe-read-file-form file))))

(defun role-directory (role)
  "The absolute directory of ROLE (:resource, :helper, :data ...), or NIL when not
installed or when the layout has no such role."
  (let ((relative (cdr (assoc role (getf (layout) :roles)))))
    (when relative
      (uiop:merge-pathnames*
       (uiop:parse-unix-namestring relative :ensure-directory t)
       (layout-directory)))))

(defun resource-path (relative &key (role :resource))
  "The pathname of RELATIVE, a /-separated path below ROLE's directory, or NIL when
ROLE-DIRECTORY is. Does not check that the file exists."
  (let ((directory (role-directory role)))
    (when directory
      (uiop:merge-pathnames* (uiop:parse-unix-namestring relative) directory))))
