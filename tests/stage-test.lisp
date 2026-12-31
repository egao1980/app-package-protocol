(in-package #:app-package-protocol/tests)

(defun staged-application (directory &rest overrides)
  "A program tree, web assets, a helper and a literal configuration file."
  (make-dist directory)
  (apply #'simple-application directory
         (append overrides
                 (list :payloads
                       (list (make-payload :source (merge-pathnames "dist/" directory)
                                           :role :program)
                             (make-payload :source (merge-pathnames "www/" directory)
                                           :role :resource :destination "www/")
                             (make-payload :source (merge-pathnames "tool" directory)
                                           :role :helper)
                             (make-payload :source "key=value" :role :configuration
                                           :destination "app.conf" :mode #o600))))))

(deftest payloads-land-under-their-role-directories
  (with-fixture (dir temp-dir)
    (let* ((app (staged-application dir))
           (tree (stage-payloads app (make-instance 'test-backend))))
      (flet ((mode (path) (tree-entry-mode (tree-entry tree path))))
        (ok (equal '("etc/app/app.conf"
                     "opt/app/bin/app-package.sexp"
                     "opt/app/bin/hello"
                     "opt/app/bin/lib/libfoo.so"
                     "opt/app/bin/licenses/foo/LICENSE"
                     "opt/app/bin/tool"
                     "opt/app/share/www/index.html")
                   (mapcar #'tree-entry-path
                           (remove :directory (tree-entries tree)
                                   :key #'tree-entry-type))))
        (ok (eql #o755 (mode "opt/app/bin/hello")))
        (ok (eql #o755 (mode "opt/app/bin/lib/libfoo.so")))
        (ok (eql #o755 (mode "opt/app/bin/tool")))
        (ok (eql #o644 (mode "opt/app/share/www/index.html")))
        (ok (eql #o600 (mode "etc/app/app.conf")))
        (ok (eql #o644 (mode "opt/app/bin/app-package.sexp")))
        (ok (equal "key=value" (tree-file-string tree "etc/app/app.conf")))
        (ok (equal "<h1>hello</h1>"
                   (tree-file-string tree "opt/app/share/www/index.html")))
        (ok (equal "ELF" (tree-file-string tree "opt/app/bin/lib/libfoo.so")))))))

(deftest the-primary-executable-is-always-executable
  (with-fixture (dir temp-dir)
    (make-dist dir)
    (let* ((app (simple-application
                 dir :payloads (list (make-payload
                                      :source (merge-pathnames "dist/" dir)
                                      :role :program :mode #o644))))
           (tree (stage-payloads app (make-instance 'test-backend))))
      (ok (eql #o755 (tree-entry-mode (tree-entry tree "opt/app/bin/hello"))))
      (ok (eql #o644 (tree-entry-mode
                      (tree-entry tree "opt/app/bin/lib/libfoo.so")))))))

(deftest the-layout-file-says-where-each-role-is
  (with-fixture (dir temp-dir)
    (let* ((app (staged-application dir))
           (tree (stage-payloads app (make-instance 'test-backend)))
           (layout (let ((*read-eval* nil))
                     (read-from-string
                      (tree-file-string tree "opt/app/bin/app-package.sexp"))))
           (roles (getf layout :roles)))
      (ok (equal "hello" (getf layout :name)))
      (ok (equal "1.2.3" (getf layout :version)))
      (ok (eq :test (getf layout :format)))
      (ok (null (set-exclusive-or +payload-roles+ (mapcar #'car roles)))
          "every role has an entry")
      (flet ((relative (role) (cdr (assoc role roles))))
        (ok (equal "" (relative :program)))
        (ok (equal "" (relative :helper)))
        (ok (equal "lib/" (relative :library)))
        (ok (equal "../share/" (relative :resource)))
        (ok (equal "../doc/" (relative :documentation)))
        (ok (equal "../../../etc/app/" (relative :configuration)))
        (ok (equal "../../../var/app/" (relative :data)))))))

(deftest a-missing-payload-source-can-be-left-out-or-replaced
  (with-fixture (dir temp-dir)
    (make-dist dir)
    (let* ((missing (make-payload :source (merge-pathnames "absent/" dir)
                                  :role :resource))
           (app (simple-application
                 dir :payloads (list (make-payload
                                      :source (merge-pathnames "dist/" dir)
                                      :role :program)
                                     missing)))
           (backend (make-instance 'test-backend)))
      (ok (signals (setf *sink* (stage-payloads app backend))
                   'missing-payload-source))
      (let* ((seen nil)
             (tree (handler-bind ((missing-payload-source
                                    (lambda (c)
                                      (setf seen (missing-payload-source-payload c))
                                      (continue c))))
                     (stage-payloads app backend))))
        (ok (eq missing seen))
        (ok (tree-entry tree "opt/app/bin/hello"))
        (ok (null (tree-entry tree "opt/app/share")) "continue leaves it out"))
      (let ((tree (handler-bind ((missing-payload-source
                                   (lambda (c)
                                     (use-value (merge-pathnames "www/" dir) c))))
                    (stage-payloads app backend))))
        (ok (equal "<h1>hello</h1>"
                   (tree-file-string tree "opt/app/share/index.html"))
            "use-value takes another source")))))

(deftest a-backend-adds-its-own-files
  (with-fixture (dir temp-dir)
    (let ((tree (stage-application (staged-application dir)
                                   (make-instance 'test-backend))))
      (ok (equal "hello 1.2.3" (tree-file-string tree "opt/app/MANIFEST")))
      (ok (tree-entry tree "opt/app/bin/hello")))))
