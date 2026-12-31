(in-package #:app-package-protocol)

;;; Building the executable with `cl-repo bundle`. The user loads a
;;; process-protocol backend.

(defun bundle-command (system &key output compression (cl-repo "cl-repo"))
  "The command line of `cl-repo bundle SYSTEM` as a list, the program CL-REPO
first. OUTPUT is the directory to write, a string (passed as it is) or a pathname."
  (append (list cl-repo "bundle" system)
          (when output
            (list "--output" (if (stringp output)
                                 output
                                 (uiop:native-namestring output))))
          (when compression
            (list "--compression"))))

(defun run-command (command directory)
  "Run COMMAND in DIRECTORY. Returns its exit code, NIL when it could not be
started, and what it printed, or why it did not start."
  (handler-case (process-protocol:run command :directory directory
                                              :output :string
                                              :error-output :string)
    (process-protocol:process-error (condition)
      (values nil (princ-to-string condition)))
    (:no-error (exit-code output error-output &rest more)
      (declare (ignore more))
      (values exit-code (concatenate 'string output error-output)))))

(defun bundle-application (system &key (directory (uiop:getcwd)) output
                                    compression (cl-repo "cl-repo"))
  "Build SYSTEM's executable with `cl-repo bundle`, run in DIRECTORY, and return the
output directory: OUTPUT, or dist/SYSTEM/, under DIRECTORY. It is the source of a
:program payload. A command that fails or cannot be started signals BUNDLE-FAILED
(restarts RETRY, and USE-VALUE with a directory that already holds the bundle)."
  (let* ((directory (uiop:ensure-directory-pathname directory))
         (output-directory
           (if (stringp output)
               (uiop:parse-native-namestring output :ensure-directory t)
               (uiop:ensure-directory-pathname
                (or output (format nil "dist/~A/" system)))))
         (command (bundle-command system :output output :compression compression
                                         :cl-repo cl-repo)))
    (loop
      (multiple-value-bind (exit-code printed) (run-command command directory)
        (when (eql 0 exit-code)
          (return (merge-pathnames output-directory directory)))
        (restart-case (error 'bundle-failed :command command
                                            :exit-code exit-code
                                            :output printed)
          (retry ()
            :report "Run the command again.")
          (use-value (value)
            :report "Use a directory that already holds the bundle."
            :interactive (lambda () (read-value "Directory (evaluated)"))
            (return value)))))))
