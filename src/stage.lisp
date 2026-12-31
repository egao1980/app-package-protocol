(in-package #:app-package-protocol)

;;; Which files the payloads put where. The problem checks and STAGE-PAYLOADS both
;;; use PAYLOAD-FILES, so what validation says is what staging does.

(defun source-present-p (source)
  "True when SOURCE exists; literal content always does."
  (etypecase source
    (pathname (if (directory-source-p source)
                  (stack-pathlib:directory-p source)
                  (stack-pathlib:file-p source)))
    ((or string octets) t)))

(defun files-below (directory)
  "A sorted list of (RELATIVE-PATH . PATHNAME) for every file below DIRECTORY."
  (let ((files (loop for (nil files) in (stack-pathlib:walk directory)
                     append (loop for file in files
                                  for relative = (stack-pathlib:relative-to
                                                  file directory)
                                  collect (cons (stack-pathlib:as-posix relative)
                                                (stack-pathlib:path-pathname
                                                 file))))))
    (sort files #'string< :key #'car)))

(defun payload-files (payload application backend
                      &optional (source (payload-source payload)))
  "The files of PAYLOAD as (TREE-PATH . CONTENT), without reading them. SOURCE,
which must exist, stands in for the payload's own."
  (let ((destination (join-tree-path
                      (role-directory backend application (payload-role payload))
                      (payload-destination payload))))
    (cond ((directory-source-p source)
           (loop for (relative . file) in (files-below source)
                 collect (cons (join-tree-path destination relative) file)))
          ;; A file that replaces a directory goes into its destination.
          ((and (pathnamep source) (directory-source-p (payload-source payload)))
           (list (cons (join-tree-path destination (source-file-name source))
                       source)))
          (t (list (cons destination source))))))

(defun application-files (application backend &key (role nil role-p))
  "The tree paths of all payload files whose source exists; with ROLE, of the
payloads of that role."
  (loop for payload in (application-payloads application)
        when (and (or (not role-p) (eq role (payload-role payload)))
                  (source-present-p (payload-source payload)))
          append (mapcar #'car (payload-files payload application backend))))

;;; Executables

(defun executable-paths (entry-point application backend)
  "The tree paths ENTRY-POINT's executable may have, the preferred one first."
  (let ((path (join-tree-path (role-directory backend application :program)
                              (entry-point-executable entry-point))))
    (if (eq :windows (backend-os backend))
        (list (concatenate 'string path ".exe") path)
        (list path))))

(defun entry-point-path (entry-point application backend)
  "The path in the package of the file ENTRY-POINT runs, or NIL when no :program
payload holds it. With a backend whose OS is :windows that is <executable>.exe
when there is one."
  (let ((programs (application-files application backend :role :program)))
    (find-if (lambda (path) (member path programs :test #'string=))
             (executable-paths entry-point application backend))))

;;; The layout file, read by app-package-protocol/runtime

(defun relative-directory (from to)
  "The directory TO as seen from the directory FROM, both relative to one root:
\"\" when they are the same, else ending in /."
  (flet ((segments (directory)
           (remove "" (path-segments directory) :test #'string=)))
    (let* ((from (segments from))
           (to (segments to))
           (common (or (mismatch from to :test #'string=) (length from))))
      (format nil "~{~A/~}"
              (append (make-list (- (length from) common)
                                 :initial-element "..")
                      (nthcdr common to))))))

(defun layout-text (application backend)
  "The content of app-package.sexp."
  (let* ((program (role-directory backend application :program))
         (roles (loop for role in +payload-roles+
                      for directory = (role-directory backend application role)
                      collect (cons role (relative-directory program directory))))
         (layout (list :name (application-name application)
                       :version (application-version application)
                       :format (backend-format backend)
                       :roles roles)))
    ;; Not readably: SBCL would write base strings with #., and the reader of
    ;; this file has *READ-EVAL* NIL.
    (with-standard-io-syntax
      (let ((*print-readably* nil))
        (format nil "~S~%" layout)))))

;;; Staging

(defun read-value (prompt)
  "Ask for a form, for interactive restarts. Returns a list of the value."
  (format *query-io* "~A: " prompt)
  (force-output *query-io*)
  (list (eval (read *query-io*))))

(defun find-source (payload application backend)
  "PAYLOAD's source, or the one given in its place, or NIL to leave it out."
  (let ((source (payload-source payload)))
    (loop until (source-present-p source)
          do (restart-case (error 'missing-payload-source
                                  :payload payload :source source
                                  :application application :backend backend)
               (use-value (value)
                 :report "Use another source."
                 :interactive (lambda () (read-value "Source (evaluated)"))
                 (setf source value))
               (continue ()
                 :report "Leave the payload out."
                 (return-from find-source nil))))
    source))

(defun stage-payloads (application backend)
  "A fresh install tree with every payload file under its role's directory, and the
layout file app-package.sexp in the :program directory. The primary entry point's
executable has mode #o755. A backend's STAGE-APPLICATION starts from this. A source
that does not exist signals MISSING-PAYLOAD-SOURCE (restarts USE-VALUE, CONTINUE)."
  (let* ((tree (make-install-tree))
         (primary (application-primary-entry-point application))
         (executables (and primary
                           (executable-paths primary application backend))))
    (dolist (payload (application-payloads application))
      (let ((source (find-source payload application backend)))
        (when source
          (loop for (path . content)
                  in (payload-files payload application backend source)
                for executable-p = (member path executables :test #'string=)
                do (tree-add-file tree path content
                                  :mode (if executable-p
                                            #o755
                                            (payload-mode payload)))))))
    (tree-add-file tree
                   (join-tree-path (role-directory backend application :program)
                                   "app-package.sexp")
                   (layout-text application backend))
    tree))
