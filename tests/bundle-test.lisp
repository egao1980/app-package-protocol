(in-package #:app-package-protocol/tests)

(deftest the-bundle-command-line
  (ok (equal '("cl-repo" "bundle" "hello") (bundle-command "hello")))
  (ok (equal '("cl-repo" "bundle" "hello" "--compression")
             (bundle-command "hello" :compression t)))
  (ok (equal '("my-cl-repo" "bundle" "hello" "--output" "out" "--compression")
             (bundle-command "hello" :output "out" :compression t
                                     :cl-repo "my-cl-repo"))))

(deftest a-failed-bundle-is-a-condition-with-restarts
  (with-fixture (dir temp-dir)
    (let ((program "no-such-program-app-package-protocol-test"))
      (ok (signals (setf *sink* (bundle-application "hello" :directory dir
                                                            :cl-repo program))
                   'bundle-failed))
      (ok (signals (setf *sink* (bundle-application "hello" :directory dir
                                                            :cl-repo program))
                   'app-package-error))
      (let* ((seen nil)
             (built (merge-pathnames "already-built/" dir))
             (result (handler-bind ((bundle-failed
                                      (lambda (c)
                                        (setf seen c)
                                        (use-value built c))))
                       (bundle-application "hello" :directory dir
                                                   :cl-repo program))))
        (ok (equal built result) "use-value supplies a directory")
        (ok (equal (list program "bundle" "hello")
                   (subseq (bundle-failed-command seen) 0 3)))
        (ok (search "hello" (princ-to-string seen)))))))
