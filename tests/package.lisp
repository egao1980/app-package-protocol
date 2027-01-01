(defpackage #:app-package-protocol/tests
  (:use #:cl #:rove #:app-package-protocol)
  (:import-from #:rove-fixtures #:deffixture #:with-fixture #:yield))

(in-package #:app-package-protocol/tests)

(defvar *sink* nil
  "Results of calls whose value is not used, so the compiler keeps the call.")

;;; Files

(defvar *directory-counter* 0)

(deffixture temp-dir ()
  (let ((dir (merge-pathnames
              (format nil "app-package-test-~36R-~D/"
                      (random (expt 36 8)) (incf *directory-counter*))
              (uiop:temporary-directory))))
    (ensure-directories-exist dir)
    (yield dir)
    (uiop:delete-directory-tree dir :validate t :if-does-not-exist :ignore)))

(defun ascii (string)
  (map '(vector (unsigned-byte 8)) #'char-code string))

(defun write-file (directory relative content)
  "Write CONTENT (a string of ASCII or octets) to RELATIVE under DIRECTORY."
  (let ((path (merge-pathnames relative directory)))
    (ensure-directories-exist path)
    (with-open-file (out path :direction :output :if-exists :supersede
                              :element-type '(unsigned-byte 8))
      (write-sequence (if (stringp content) (ascii content) content) out))
    path))

(defun file-octets (path)
  (with-open-file (in path :element-type '(unsigned-byte 8))
    (let ((data (make-array (file-length in) :element-type '(unsigned-byte 8))))
      (read-sequence data in)
      data)))

(defun png (width &optional (height width))
  "PNG octets of a grey WIDTH x HEIGHT picture."
  (image-protocol:encode-image
   (image-protocol:make-image
    :width width :height height :format :rgba
    :pixels (make-array (* 4 width height) :element-type '(unsigned-byte 8)
                                           :initial-element 128))
   :png))

(defun hex (octets)
  (format nil "~(~{~2,'0X~}~)" (coerce octets 'list)))

;;; A backend written with the exported protocol only

(defclass test-backend (package-backend)
  ((capabilities :initarg :capabilities :reader backend-capabilities
                 :initform '(:console-entry-point :gui-entry-point
                             :commands-on-path :icons :desktop-entry
                             :file-associations :url-schemes :autostart
                             :service-system-scope :service-user-scope
                             :service-restart :service-restart-delay
                             :service-user-account :service-environment
                             :service-working-directory
                             :service-dependencies :service-log-file
                             :os-requirements :install-hooks :signing))))

(defclass test-windows-backend (test-backend) ())

(defmethod backend-format ((backend test-backend)) :test)
(defmethod backend-os ((backend test-backend)) :linux)
(defmethod backend-os ((backend test-windows-backend)) :windows)

(defmethod role-directory ((backend test-backend) application role)
  (declare (ignore application))
  (ecase role
    ((:program :helper) "opt/app/bin/")
    (:library "opt/app/bin/lib/")
    (:resource "opt/app/share/")
    ((:documentation :license) "opt/app/doc/")
    (:configuration "etc/app/")
    (:data "var/app/")))

(defmethod application-problems append (application (backend test-backend))
  (unless (application-vendor application)
    (list (make-condition 'application-problem
                          :kind :missing-vendor :subject application
                          :message "the test backend needs a vendor"))))

(defmethod stage-application (application (backend test-backend))
  (let ((tree (stage-payloads application backend)))
    (tree-add-file tree "opt/app/MANIFEST"
                   (format nil "~A ~A" (application-name application)
                           (application-version application)))
    tree))

(defmethod package-file-name (application (backend test-backend))
  (format nil "~A-~A.tar" (application-name application)
          (application-version application)))

(defmethod build-package (application (backend test-backend)
                          &key output-directory overwrite)
  (declare (ignore overwrite))
  (let* ((tree (stage-application application backend))
         (path (merge-pathnames (package-file-name application backend)
                                output-directory)))
    (with-open-file (out path :direction :output :if-exists :supersede
                              :element-type '(unsigned-byte 8))
      (write-sequence (compression-protocol:write-archive-bytes
                       (tree-archive-entries tree) :format :tar)
                      out))
    (make-package-result :path path :application application
                         :backend backend :tree tree)))

(defclass test-directory-backend (test-backend) ())

(defmethod package-file-name (application (backend test-directory-backend))
  (format nil "~A-dir" (application-name application)))

(defmethod build-package (application (backend test-directory-backend)
                          &key output-directory overwrite)
  (declare (ignore overwrite))
  (let* ((tree (stage-application application backend))
         (path (uiop:ensure-directory-pathname
                (merge-pathnames (package-file-name application backend)
                                 output-directory))))
    (write-tree tree path)
    (make-package-result :path path :application application
                         :backend backend :tree tree)))

;;; Descriptions

(defun make-dist (directory)
  "A stand-in for dist/hello/ of cl-repo bundle, and a web directory."
  (write-file directory "dist/hello" "#!/bin/sh")
  (write-file directory "dist/lib/libfoo.so" "ELF")
  (write-file directory "dist/licenses/foo/LICENSE" "MIT")
  (write-file directory "www/index.html" "<h1>hello</h1>")
  (write-file directory "tool" "helper")
  directory)

(defun manifest-text (&rest overrides)
  "The bundle.sexp that cl-repo bundle writes for make-dist's dist/."
  (with-standard-io-syntax
      (prin1-to-string
       (append overrides
               '(:bundle-format 1 :name "hello" :system "hello" :version "1.2.3"
                 :executable "hello" :application-type :console
                 :os "linux" :arch "amd64" :lisp (:type "SBCL" :version "2.6.11")
                 :libraries ("lib/libfoo.so") :helpers nil :data nil
                 :licenses ("licenses/foo/LICENSE"))))))

(defun world-manifest-text (&rest overrides)
  "The bundle.sexp that cl-repo bundle --target emscripten/wasm32 writes."
  (with-standard-io-syntax
      (prin1-to-string
       (append overrides
               '(:bundle-format 1 :name "app" :system "hello" :version "1.2.3"
                 :executable nil :os "emscripten" :arch "wasm32" :world "app.mir"
                 :keep-functions ("hello:start" "hello:entry")
                 :vm ("miser-worker.js" "miser-worker.wasm")
                 :data ("js/modules.js"))))))

(defun simple-application (directory &rest overrides)
  "One console entry point over DIRECTORY's dist/, with a vendor."
  (apply #'make-application
         (append overrides
                 (list :name "hello" :version "1.2.3" :vendor "Example Org"
                       :payloads (list (make-payload
                                        :source (merge-pathnames "dist/" directory)
                                        :role :program))
                       :entry-points (list (make-entry-point
                                            :name "hello"
                                            :executable "hello"))))))

(defun names (conditions reader)
  (mapcar reader conditions))
