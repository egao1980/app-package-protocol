(in-package #:app-package-protocol/tests)

(deftest the-default-architecture-is-the-hosts
  (ok (member (backend-architecture (make-instance 'test-backend))
              '("amd64" "arm64") :test #'equal))
  (ok (equal "riscv64" (backend-architecture
                        (make-instance 'test-backend :architecture "riscv64")))))

(deftest build-package-describes-its-result
  (with-fixture (dir temp-dir)
    (let* ((app (staged-application dir))
           (backend (make-instance 'test-backend))
           (out (merge-pathnames "out/nested/" dir))
           (result (build-package app backend :output-directory out))
           (path (package-result-path result)))
      (ok (typep result 'package-result))
      (ok (uiop:file-exists-p path) "the output directory was created")
      (ok (equal "hello-1.2.3.tar" (file-namestring path)))
      (ok (uiop:file-exists-p (merge-pathnames "hello-1.2.3.tar" out)))
      (ok (eq app (package-result-application result)))
      (ok (eq backend (package-result-backend result)))
      (ok (eq :test (package-result-format result)))
      (ok (equal (mapcar #'tree-entry-path
                         (tree-entries (stage-application app backend)))
                 (package-result-paths result)))
      (ok (member "opt/app/MANIFEST" (package-result-paths result) :test #'equal))
      (let ((octets (file-octets path)))
        (ok (= (length octets) (package-result-size result)))
        (ok (equal (hex (crypto-protocol:digest octets :algorithm :sha256))
                   (package-result-checksum result)))
        (ok (equal (hex (crypto-protocol:digest octets :algorithm :md5))
                   (package-result-checksum result :algorithm :md5)))
        (ok (= 64 (length (package-result-checksum result))))
        (let ((archive (compression-protocol:open-archive octets :format :tar)))
          (ok (member "opt/app/MANIFEST"
                      (mapcar #'compression-protocol:archive-entry-name
                              (compression-protocol:archive-entries archive))
                      :test #'equal)))))))

(deftest a-directory-result-has-a-size-and-no-checksum
  (with-fixture (dir temp-dir)
    (let ((tree (make-install-tree))
          (target (merge-pathnames "folder/" dir))
          (backend (make-instance 'test-backend)))
      (tree-add-file tree "bin/hello" "#!/bin/sh")
      (tree-add-file tree "share/data.bin" "data")
      (write-tree tree target)
      (let ((result (make-package-result
                     :path target :backend backend :tree tree
                     :application (make-application :name "hello" :version "1"))))
        (ok (= 13 (package-result-size result)))
        (ok (null (package-result-checksum result)))
        (ok (equal '("bin" "bin/hello" "share" "share/data.bin")
                   (package-result-paths result)))))))

(deftest build-package-validates-first
  (with-fixture (dir temp-dir)
    (make-dist dir)
    (let ((out (merge-pathnames "out/" dir)))
      (ok (signals (setf *sink* (build-package
                                 (simple-application dir :entry-points '())
                                 (make-instance 'test-backend)
                                 :output-directory out))
                   'invalid-application))
      (ok (null (uiop:directory-files out)) "nothing was written")
      (let* ((warned '())
             (app (simple-application
                   dir :icons (make-icon-set :sources (list (png 16)))))
             (backend (make-instance 'test-backend
                                     :capabilities '(:console-entry-point)))
             (result (handler-bind ((unsupported-feature
                                      (lambda (c)
                                        (push (unsupported-feature-name c) warned)
                                        (muffle-warning c))))
                       (build-package app backend :output-directory out))))
        (ok (equal '(:icons) warned))
        (ok (uiop:file-exists-p (package-result-path result)))))))

(deftest an-existing-package-is-not-replaced-silently
  (with-fixture (dir temp-dir)
    (make-dist dir)
    (let ((app (simple-application dir))
          (backend (make-instance 'test-backend))
          (out (merge-pathnames "out/" dir)))
      (build-package app backend :output-directory out)
      (ok (signals (setf *sink* (build-package app backend :output-directory out))
                   'package-exists))
      (ok (typep (build-package app backend :output-directory out :overwrite t)
                 'package-result))
      (let* ((seen nil)
             (result (handler-bind ((package-exists
                                      (lambda (c)
                                        (setf seen (package-exists-path c))
                                        (continue c))))
                       (build-package app backend :output-directory out))))
        (ok (equal "hello-1.2.3.tar" (file-namestring seen)))
        (ok (typep result 'package-result) "continue replaces the file")))))

(deftest a-replaced-directory-keeps-no-stale-file
  (with-fixture (dir temp-dir)
    (make-dist dir)
    (let ((app (simple-application dir))
          (backend (make-instance 'test-directory-backend))
          (out (merge-pathnames "out/" dir)))
      (write-file dir "out/other.txt" "not the package's")
      (let ((path (package-result-path (build-package app backend :output-directory out))))
        (write-file path "old.txt" "of the last build")
        (ok (signals (setf *sink* (build-package app backend :output-directory out))
                     'package-exists))
        (ok (uiop:file-exists-p (merge-pathnames "old.txt" path)))
        (build-package app backend :output-directory out :overwrite t)
        (ok (not (uiop:file-exists-p (merge-pathnames "old.txt" path))))
        (ok (uiop:file-exists-p (merge-pathnames "out/other.txt" dir)))))))

(deftest a-relative-output-directory
  (with-fixture (dir temp-dir)
    (make-dist dir)
    (uiop:with-current-directory (dir)
      ;; The process directory decides, whatever the default pathname is.
      (let* ((*default-pathname-defaults* (merge-pathnames "elsewhere/" dir))
             (path (package-result-path
                    (build-package (simple-application dir)
                                   (make-instance 'test-backend)
                                   :output-directory #p"out/"))))
        (ok (uiop:absolute-pathname-p path))
        (ok (uiop:file-exists-p (merge-pathnames "out/hello-1.2.3.tar" dir)))))))

(deftest signing-is-described-not-built
  (with-fixture (dir temp-dir)
    (make-dist dir)
    (let* ((backend (make-instance 'test-backend))
           (result (build-package (simple-application dir) backend
                                  :output-directory (merge-pathnames "out/" dir)))
           (signing (make-signing
                     :identity (stack-secrets:make-secret-ref :name "sign"
                                                              :key "id"))))
      (ok (signals (setf *sink* (sign-package result backend signing))
                   'package-unsupported-operation))
      (ok (signals (setf *sink* (sign-package result backend signing))
                   'app-package-error))
      (let ((condition (handler-case (sign-package result backend signing)
                         (package-unsupported-operation (c) c))))
        (ok (eq :sign (unsupported-operation-name condition)))
        (ok (eq backend (unsupported-operation-backend condition)))))))
