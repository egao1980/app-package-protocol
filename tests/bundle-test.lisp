(in-package #:app-package-protocol/tests)

(deftest the-bundle-command-line
  (ok (equal '("cl-repo" "bundle" "hello") (bundle-command "hello")))
  (ok (equal '("cl-repo" "bundle" "hello" "--compression")
             (bundle-command "hello" :compression t)))
  (ok (equal '("my-cl-repo" "bundle" "hello" "--output" "out" "--compression")
             (bundle-command "hello" :output "out" :compression t
                                     :cl-repo "my-cl-repo"))))

(deftest the-command-line-of-a-world-for-the-browser
  (ok (equal '("cl-repo" "bundle" "hello" "--output" "out"
               "--target" "emscripten/wasm32" "--miser" "/src/miser/"
               "--asdf" "/src/asdf.lisp" "--work" "/tmp/w" "--strip-level" "0")
             (bundle-command "hello" :output "out" :target "emscripten/wasm32"
                                     :miser "/src/miser/" :asdf "/src/asdf.lisp"
                                     :work "/tmp/w" :strip-level 0)))
  (ok (equal (list "--work" (uiop:native-namestring #p"/tmp/w/"))
             (last (bundle-command "hello" :work #p"/tmp/w/") 2))
      "a pathname is passed as the host writes it")
  (with-fixture (dir temp-dir)
    (let ((program (fake-cl-repo dir :exit-code 2)))
      (ok (search "0.59.0"
                  (handler-case (bundle-application "hello" :directory dir
                                                            :cl-repo program
                                                            :target "emscripten/wasm32")
                    (bundle-failed (c) (princ-to-string c))))
          "the report of an old cl-repo names the one that is needed"))))

(defun fake-cl-repo (directory &key (exit-code 0) prints)
  "The path of a program in DIRECTORY that prints a line, then PRINTS, and exits."
  (uiop:native-namestring
   (if (uiop:os-windows-p)
       (write-file directory "cl-repo.cmd"
                   (format nil "@echo Bundled hello~C~C@echo ~A~C~C@exit /b ~D~C~C"
                           #\Return #\Newline (or prints "done")
                           #\Return #\Newline exit-code #\Return #\Newline))
       (let ((path (write-file directory "cl-repo"
                               (format nil "#!/bin/sh~%echo 'Bundled hello'~%~
                                            echo '~A'~%exit ~D~%"
                                       (or prints "done") exit-code))))
         (uiop:run-program (list "chmod" "+x" (uiop:native-namestring path)))
         path))))

(deftest a-gui-bundle
  (ok (equal '("cl-repo" "bundle" "hello" "--gui")
             (bundle-command "hello" :gui t)))
  (ok (equal '("cl-repo" "bundle" "hello" "--output" "out" "--compression" "--gui")
             (bundle-command "hello" :output "out" :compression t :gui t)))
  (with-fixture (dir temp-dir)
    (let ((program (fake-cl-repo dir :exit-code 2)))
      (flet ((report (&rest options)
               (handler-case (apply #'bundle-application "hello" :directory dir
                                                                 :cl-repo program options)
                 (bundle-failed (c) (princ-to-string c)))))
        (ok (search "0.57.0" (report :gui t))
            "the report of an old cl-repo names the one that is needed")
        (ok (not (search "0.57.0" (report))))))))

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

(deftest where-the-bundle-is
  (with-fixture (dir temp-dir)
    (let ((named (merge-pathnames "dist/other-name/" dir)))
      (flet ((bundle (prints)
               (bundle-application "hello" :directory dir
                                           :cl-repo (fake-cl-repo dir :prints prints))))
        (ok (equal (merge-pathnames "dist/hello/" dir) (bundle nil))
            "a cl-repo that does not print the directory: the default one")
        (ok (equal (merge-pathnames "dist/hello/" dir)
                   (bundle (uiop:native-namestring named)))
            "a directory without a manifest is not taken for the bundle")
        (write-file dir "dist/other-name/bundle.sexp" (manifest-text))
        (ok (equal (truename named)
                   (truename (bundle (uiop:native-namestring named))))
            "the directory cl-repo prints last, whatever the bundle's name")))))
