(in-package #:app-package-protocol/tests)

(deftest outside-a-package-there-is-no-layout
  (with-fixture (dir temp-dir)
    (let ((app-package-runtime:*layout-directory* dir))
      (ok (not (app-package-runtime:installed-p)))
      (ok (null (app-package-runtime:layout)))
      (ok (null (app-package-runtime:role-directory :resource)))
      (ok (null (app-package-runtime:resource-path "www/index.html"))))))

(deftest a-packaged-application-finds-its-directories
  (with-fixture (dir temp-dir)
    (let* ((app (staged-application dir))
           (root (merge-pathnames "root/" dir))
           (tree (stage-payloads app (make-instance 'test-backend))))
      (write-tree tree root)
      (let ((app-package-runtime:*layout-directory*
              (merge-pathnames "opt/app/bin/" root)))
        (ok (app-package-runtime:installed-p))
        (ok (equal "hello" (getf (app-package-runtime:layout) :name)))
        (ok (eq :test (getf (app-package-runtime:layout) :format)))
        (ok (equal (truename (merge-pathnames "opt/app/share/" root))
                   (truename (app-package-runtime:role-directory :resource))))
        (ok (equal (truename (merge-pathnames "opt/app/bin/" root))
                   (truename (app-package-runtime:role-directory :program))))
        (ok (equal (truename (merge-pathnames "etc/app/" root))
                   (truename (app-package-runtime:role-directory :configuration))))
        (ok (equalp (ascii "<h1>hello</h1>")
                    (file-octets (app-package-runtime:resource-path
                                  "www/index.html"))))
        (ok (equalp (ascii "helper")
                    (file-octets (app-package-runtime:resource-path
                                  "tool" :role :helper))))
        (ok (null (app-package-runtime:role-directory :no-such-role)))
        (ok (null (app-package-runtime:resource-path "x" :role :no-such-role)))))))
