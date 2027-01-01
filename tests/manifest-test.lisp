(in-package #:app-package-protocol/tests)

(deftest reading-a-bundle-manifest
  (with-fixture (dir temp-dir)
    (ok (null (bundle-manifest dir)) "a directory without one")
    (write-file dir "bundle.sexp" (manifest-text :helpers '("lib/helper")))
    (let ((manifest (bundle-manifest dir)))
      (ok (equal "hello" (getf manifest :executable)))
      (ok (eq :console (getf manifest :application-type)))
      (ok (equal '("lib/helper") (getf manifest :helpers))))))

(deftest a-manifest-that-cannot-be-used
  (with-fixture (dir temp-dir)
    (loop for (text why)
            in `((,(manifest-text :bundle-format 2) "a newer format")
                 (,(manifest-text :executable nil) "no executable")
                 (,(manifest-text :application-type :tui) "an unknown type")
                 ("(:bundle-format 1 :executable" "cut short")
                 ("(:bundle-format 1 . 2)" "not a property list")
                 ("" "empty")
                 ("#.(error \"evaluated\")" "not data"))
          do (write-file dir "bundle.sexp" text)
             (let ((condition (handler-case (bundle-manifest dir)
                                (invalid-bundle-manifest (c) c))))
               (ok (typep condition 'app-package-error) why)
               (ok (equal "bundle.sexp"
                          (file-namestring
                           (invalid-bundle-manifest-path condition))))
               (ok (search "bundle.sexp" (princ-to-string condition)))))))

(deftest the-bundle-an-entry-point-runs
  (with-fixture (dir temp-dir)
    (make-dist dir)
    (let ((linux (make-instance 'test-backend))
          (windows (make-instance 'test-windows-backend))
          (dist (merge-pathnames "dist/" dir)))
      (flet ((bundle (backend &key (destination "") (executable "hello") source)
               (let ((app (simple-application
                           dir
                           :payloads (list (make-payload :source (or source dist)
                                                         :role :program
                                                         :destination destination))
                           :entry-points (list (make-entry-point
                                                :name "hello"
                                                :executable executable)))))
                 (entry-point-bundle (application-primary-entry-point app)
                                     app backend))))
        (ok (null (bundle linux)) "no manifest: not known to be a bundle")
        (write-file dir "dist/bundle.sexp" (manifest-text :application-type :gui))
        (ok (eq :gui (getf (bundle linux) :application-type)))
        (ok (bundle linux :destination "app/" :executable "app/hello")
            "a bundle below the program directory")
        (ok (null (bundle linux :executable "lib/libfoo.so"))
            "a file of the bundle that is not its program")
        (ok (null (bundle linux :executable "missing")))
        (ok (null (bundle linux :source (merge-pathnames "hello" dist)
                                :destination "hello"))
            "the program alone, taken out of its bundle")
        (write-file dir "dist/hello.exe" "MZ")
        (write-file dir "dist/bundle.sexp" (manifest-text :executable "hello.exe"))
        (ok (bundle windows) "hello is hello.exe on Windows")))))

(deftest a-world-is-the-program-of-its-bundle
  (with-fixture (dir temp-dir)
    (write-file dir "world/app.mir" "world")
    (write-file dir "world/bundle.sexp" (world-manifest-text))
    (let* ((entry-point (make-entry-point :name "hello" :executable "app.mir" :kind :gui))
           (app (make-application
                 :name "hello" :version "1.2.3"
                 :payloads (list (make-payload :source (merge-pathnames "world/" dir)
                                               :role :program))
                 :entry-points (list entry-point)))
           (backend (make-instance 'test-backend)))
      (ok (equal "app.mir" (getf (bundle-manifest (merge-pathnames "world/" dir)) :world)))
      (ok (equal "app.mir" (getf (entry-point-bundle entry-point app backend) :world)))
      (ok (not (member :missing-executable
                       (names (application-problems app backend) #'problem-kind)))))
    (write-file dir "world/bundle.sexp" (world-manifest-text :world nil))
    (ok (signals (bundle-manifest (merge-pathnames "world/" dir))
                 'invalid-bundle-manifest)
        "neither an executable nor a world")))
