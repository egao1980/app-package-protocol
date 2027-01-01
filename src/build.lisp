(in-package #:app-package-protocol)

;;; Writing a package, and what comes out.

(defclass package-result ()
  ((path :initarg :path :reader package-result-path)
   (application :initarg :application :reader package-result-application)
   (backend :initarg :backend :reader package-result-backend)
   (paths :initarg :paths :reader package-result-paths))
  (:documentation "A package that was written. See MAKE-PACKAGE-RESULT."))

(defun make-package-result (&key path application backend tree)
  "What BUILD-PACKAGE returns: BACKEND wrote APPLICATION's install tree TREE to
PATH, a file or a directory."
  (check-type path pathname)
  (check-type application application)
  (check-type backend package-backend)
  (check-type tree install-tree)
  (make-instance 'package-result
                 :path path :application application :backend backend
                 :paths (mapcar #'tree-entry-path (tree-entries tree))))

(defun package-result-format (result)
  "The BACKEND-FORMAT of RESULT's backend."
  (backend-format (package-result-backend result)))

(defun package-result-size (result)
  "The size of the package in bytes; of every file in it when it is a directory."
  (let ((path (package-result-path result)))
    (if (stack-pathlib:directory-p path)
        (loop for (nil . file) in (files-below
                                   (uiop:ensure-directory-pathname path))
              sum (stack-pathlib:file-size file))
        (stack-pathlib:file-size path))))

(defun package-result-checksum (result &key (algorithm :sha256))
  "The digest of the package file in lower-case hex, NIL for a directory.
ALGORITHM is one of CRYPTO-PROTOCOL:DIGEST's, such as :sha256 or :md5."
  (let ((path (package-result-path result)))
    (unless (stack-pathlib:directory-p path)
      (let ((digest (crypto-protocol:digest (stack-pathlib:read-bytes path)
                                            :algorithm algorithm)))
        (format nil "~(~{~2,'0X~}~)" (coerce digest 'list))))))

(defmethod build-package :around (application (backend package-backend)
                                  &key output-directory overwrite)
  (validate-application application backend)
  (let* ((directory (merge-pathnames
                     (uiop:ensure-directory-pathname (or output-directory ""))
                     (uiop:getcwd)))
         (path (merge-pathnames
                (uiop:parse-native-namestring
                 (package-file-name application backend))
                directory)))
    (stack-pathlib:mkdir directory)
    (when (and (not overwrite) (stack-pathlib:exists-p path))
      (restart-case (error 'package-exists :path path :application application
                                           :backend backend)
        (continue ()
          :report "Replace it."
          (setf overwrite t))))
    ;; WRITE-TREE only adds files: what the old package had and the new one has not
    ;; would stay.
    (when (uiop:directory-exists-p path)
      (uiop:delete-directory-tree (uiop:ensure-directory-pathname path) :validate t))
    (call-next-method application backend :output-directory directory
                                          :overwrite overwrite)))

(defmethod sign-package (result (backend package-backend) signing &key store)
  (declare (ignore result signing store))
  (error 'package-unsupported-operation :name :sign :backend backend))
