(in-package #:app-package-protocol)

;;; The manifest of a bundle, bundle.sexp: what cl-repo bundle (0.57.0 and later) says
;;; about the directory it wrote. Format: docs/reference.md of cl-repository.

(defun bundle-program (manifest)
  "The file name of what MANIFEST's bundle runs: an executable, or a world for the
browser's virtual machine."
  (or (getf manifest :executable) (getf manifest :world)))

(defun check-bundle-manifest (manifest path)
  "MANIFEST, or an INVALID-BUNDLE-MANIFEST error when it is not one of format 1."
  (flet ((check (true control &rest arguments)
           (unless true
             (error 'invalid-bundle-manifest
                    :path path :reason (apply #'format nil control arguments)))))
    (check (and (consp manifest) (ignore-errors (evenp (list-length manifest))))
           "it is not a property list")
    (let ((bundle-format (getf manifest :bundle-format))
          (program (bundle-program manifest))
          (application-type (getf manifest :application-type)))
      (check (eql 1 bundle-format)
             "its :bundle-format is ~S, this version reads 1" bundle-format)
      (check (stringp program)
             "its :executable (or :world) is ~S, not a file name" program)
      (when (getf manifest :executable)
        (check (member application-type '(:console :gui))
               "its :application-type is ~S, not :console or :gui" application-type)))
    manifest))

(defun bundle-manifest (directory)
  "What bundle.sexp in DIRECTORY, a bundle's, says: a property list with :executable,
:application-type (:console or :gui), :libraries, :helpers, :data, :licenses (files
relative to DIRECTORY), :os, :arch, :lisp and more. A bundle for the browser has no
:executable but a :world, the files :vm that run it, and :keep-functions, the functions
that JavaScript can call. NIL when there is none: another tool or a cl-repo before
0.57.0 made the directory. One that cannot be used signals INVALID-BUNDLE-MANIFEST."
  (let ((path (merge-pathnames "bundle.sexp" directory)))
    (when (uiop:file-exists-p path)
      (check-bundle-manifest
       ;; SAFE-READ-FILE-FORM reads with *READ-EVAL* NIL.
       (handler-case (uiop:safe-read-file-form path)
         (error (condition)
           (error 'invalid-bundle-manifest
                  :path path
                  :reason (format nil "it cannot be read: ~A" condition))))
       path))))

(defun entry-point-bundle (entry-point application backend)
  "The manifest (see BUNDLE-MANIFEST) of the bundle whose program ENTRY-POINT runs: its
executable, or its world for the browser. NIL when nothing says that it comes from
cl-repo bundle."
  (let ((path (entry-point-path entry-point application backend))
        (programs (role-directory backend application :program)))
    (when path
      (loop for payload in (application-payloads application)
            for source = (payload-source payload)
            for manifest = (and (eq :program (payload-role payload))
                                (directory-source-p source)
                                (bundle-manifest source))
            when (and manifest
                      (string= path (join-tree-path
                                     (join-tree-path programs
                                                     (payload-destination payload))
                                     (bundle-program manifest))))
              return manifest))))
