(in-package #:app-package-protocol)

;;; The install tree: a package's files in memory, with modes, whatever the host's
;;; file system can store. Every entry's parents are directory entries, nothing is
;;; below a file, and an addition that signals changes nothing.

(defclass install-tree ()
  ((table :initform (make-hash-table :test 'equal) :reader tree-table))
  (:documentation "Files and directories by path. See MAKE-INSTALL-TREE."))

(defclass tree-entry ()
  ((path :initarg :path :reader tree-entry-path)
   (segments :initarg :segments :reader tree-entry-segments)
   (type :initarg :type :reader tree-entry-type)
   (mode :initarg :mode :accessor tree-entry-mode)
   (content :initarg :content :initform nil :reader tree-entry-content))
  (:documentation "A file or directory of an install tree. TYPE is :file or
:directory, PATH has no final /. CONTENT is octets or a pathname."))

(defmethod print-object ((entry tree-entry) stream)
  (print-unreadable-object (entry stream :type t)
    (format stream "~A ~A ~O" (tree-entry-type entry) (tree-entry-path entry)
            (tree-entry-mode entry))))

(defun make-install-tree ()
  "An empty install tree."
  (make-instance 'install-tree))

;;; Paths

(defun ends-with-slash-p (path)
  (let ((length (length path)))
    (and (plusp length) (char= #\/ (char path (1- length))))))

(defun without-final-slash (path)
  (if (ends-with-slash-p path) (subseq path 0 (1- (length path))) path))

(defun join-tree-path (directory path)
  "PATH below DIRECTORY; either may be empty."
  (cond ((string= "" directory) path)
        ((string= "" path) directory)
        ((ends-with-slash-p directory) (concatenate 'string directory path))
        (t (concatenate 'string directory "/" path))))

(defun path-segments (path)
  (uiop:split-string path :separator "/"))

(defun segments-path (segments)
  (format nil "~{~A~^/~}" segments))

(defun parse-tree-path (path type)
  "The segments of PATH, or an INVALID-TREE-PATH error."
  (check-type path string)
  (let ((segments (path-segments
                   (if (eq type :directory) (without-final-slash path) path))))
    (when (or (null segments)             ; the empty path
              (find #\\ path)
              (some (lambda (segment)
                      (member segment '("" "." "..") :test #'string=))
                    segments))
      (error 'invalid-tree-path :path path))
    segments))

(defun segments< (a b)
  "Path order: a directory comes directly before what it holds."
  (let ((difference (mismatch a b :test #'string=)))
    (cond ((null difference) nil)
          ((= difference (length a)) t)
          ((= difference (length b)) nil)
          (t (string< (nth difference a) (nth difference b))))))

;;; Lookup

(defun tree-entries (tree)
  "TREE's entries sorted by path, a directory before what it holds."
  (sort (loop for entry being the hash-values of (tree-table tree)
              collect entry)
        #'segments< :key #'tree-entry-segments))

(defun tree-entry (tree path)
  "The entry of PATH (a directory's with or without its final /), or NIL."
  (values (gethash (without-final-slash path) (tree-table tree))))

(defun tree-entry-octets (entry)
  "The content of ENTRY; a directory has none."
  (let ((content (tree-entry-content entry)))
    (etypecase content
      (null (make-array 0 :element-type '(unsigned-byte 8)))
      (pathname (stack-pathlib:read-bytes content))
      (octets content))))

(defun tree-entry-size (entry)
  "The length of ENTRY's content in octets, 0 for a directory."
  (let ((content (tree-entry-content entry)))
    (if (pathnamep content)
        (stack-pathlib:file-size content)
        (length content))))

(defun tree-file-string (tree path)
  "The content of the file PATH decoded as UTF-8, or NIL when there is no such
file."
  (let ((entry (tree-entry tree path)))
    (when (and entry (eq :file (tree-entry-type entry)))
      (stack-pathlib:utf8-decode-strict (tree-entry-octets entry)))))

;;; Adding

(defun conflicting-path (tree segments type)
  "The path of the entry that stands in the way of a new one, or NIL: a file
among its parents, or its own path unless both are directories."
  (or (loop for count from 1 below (length segments)
            for parent = (segments-path (subseq segments 0 count))
            for entry = (tree-entry tree parent)
            when (and entry (eq :file (tree-entry-type entry)))
              return parent)
      (let* ((path (segments-path segments))
             (entry (tree-entry tree path)))
        (and entry
             (not (and (eq :directory type)
                       (eq :directory (tree-entry-type entry))))
             path))))

(defun remove-tree-path (tree path)
  "Remove the entry PATH and everything below it."
  (let ((below (concatenate 'string path "/")))
    (loop for key in (mapcar #'tree-entry-path (tree-entries tree))
          when (or (string= key path) (uiop:string-prefix-p below key))
            do (remhash key (tree-table tree)))))

(defun put-entry (tree segments type mode content)
  (let ((path (segments-path segments)))
    (setf (gethash path (tree-table tree))
          (make-instance 'tree-entry :path path :segments segments :type type
                                     :mode mode :content content))))

(defun add-entry (tree segments type mode content)
  "Add an entry and its missing parents. An entry in the way is a
DUPLICATE-TREE-PATH error with the restart CONTINUE."
  (let ((conflict (conflicting-path tree segments type)))
    (when conflict
      (restart-case (error 'duplicate-tree-path :path conflict)
        (continue ()
          :report "Replace the old entry."
          (remove-tree-path tree conflict)))))
  (loop for count from 1 below (length segments)
        for parent = (subseq segments 0 count)
        unless (tree-entry tree (segments-path parent))
          do (put-entry tree parent :directory #o755 nil))
  (let ((existing (tree-entry tree (segments-path segments))))
    (cond (existing
           (setf (tree-entry-mode existing) mode)
           existing)
          (t (put-entry tree segments type mode content)))))

(defun tree-add-file (tree path content &key (mode #o644))
  "Add the file PATH and return its entry. CONTENT is octets, a string (stored as
UTF-8) or a pathname (read when needed). Missing parents become directories of
mode #o755. Signals INVALID-TREE-PATH, and DUPLICATE-TREE-PATH (restart CONTINUE:
replace) when something is there already."
  (check-type content (or string pathname octets))
  (check-type mode file-mode)
  (add-entry tree (parse-tree-path path :file) :file mode
             (if (stringp content)
                 (stack-pathlib:utf8-encode content)
                 content)))

(defun tree-add-directory (tree path &key (mode #o755))
  "Add the directory PATH, with or without a final /, and return its entry. One
that exists gets MODE. Signals as TREE-ADD-FILE does."
  (check-type mode file-mode)
  (add-entry tree (parse-tree-path path :directory) :directory mode nil))

;;; Output

(defun tree-archive-entries (tree &key (prefix "") directories)
  "TREE as the entries COMPRESSION-PROTOCOL:WRITE-ARCHIVE-BYTES takes: a list of
(NAME OCTETS :MODE MODE), names after PREFIX. With DIRECTORIES the directories
too, their names ending in /."
  (loop for entry in (tree-entries tree)
        for directory-p = (eq :directory (tree-entry-type entry))
        for name = (concatenate 'string prefix (tree-entry-path entry)
                                (if directory-p "/" ""))
        when (or directories (not directory-p))
          collect (list name (tree-entry-octets entry)
                        :mode (tree-entry-mode entry))))

(defun set-file-mode (pathname mode)
  "Set PATHNAME's permission bits where the file system has them."
  (let* ((path (stack-pathlib:path pathname))
         (filesystem (stack-pathlib:path-filesystem path))
         (native (stack-pathlib:path-pathname path)))
    (when (stack-pathlib:fs-mode filesystem native)
      (setf (stack-pathlib:fs-mode filesystem native) mode))))

(defun write-tree (tree directory)
  "Write TREE's files and directories under DIRECTORY, with their modes where the
OS has them. Returns DIRECTORY."
  (let ((root (uiop:ensure-directory-pathname directory))
        (directories '()))
    (stack-pathlib:mkdir root)
    (dolist (entry (tree-entries tree))
      (let* ((directory-p (eq :directory (tree-entry-type entry)))
             (path (uiop:merge-pathnames*
                    (uiop:parse-unix-namestring (tree-entry-path entry)
                                                :ensure-directory directory-p)
                    root)))
        (cond (directory-p
               (stack-pathlib:mkdir path)
               (push (cons path (tree-entry-mode entry)) directories))
              (t (stack-pathlib:write-bytes path (tree-entry-octets entry)
                                            :mode (tree-entry-mode entry))))))
    ;; Deepest first, after the files: a directory may be made read-only.
    (loop for (path . mode) in directories
          do (set-file-mode path mode)))
  directory)
