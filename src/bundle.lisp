(in-package #:app-package-protocol)

;;; Building the executable with `cl-repo bundle`. The user loads a
;;; process-protocol backend.

(defun bundle-command (system &key output compression gui (cl-repo "cl-repo"))
  "The command line of `cl-repo bundle SYSTEM` as a list, the program CL-REPO
first. OUTPUT is the directory to write, a string (passed as it is) or a pathname.
GUI asks for a program without a console window (cl-repo 0.57.0 or later); NIL leaves
that to the system's .asd."
  (append (list cl-repo "bundle" system)
          (when output
            (list "--output" (if (stringp output)
                                 output
                                 (uiop:native-namestring output))))
          (when compression
            (list "--compression"))
          (when gui
            (list "--gui"))))

(defun run-command (command directory)
  "Run COMMAND in DIRECTORY. Returns its exit code, NIL when it could not be
started; what it printed, or why it did not start; and its standard output alone."
  (handler-case (process-protocol:run command :directory directory
                                              :output :string
                                              :error-output :string)
    (process-protocol:process-error (condition)
      (values nil (princ-to-string condition) ""))
    (:no-error (exit-code output error-output &rest more)
      (declare (ignore more))
      (values exit-code (concatenate 'string output error-output) output))))

(defun printed-directory (output)
  "The bundle's directory as the last line of OUTPUT names it. NIL when that line is
something else, as with a cl-repo before 0.57.0: the directory must have a manifest."
  (let* ((lines (uiop:split-string (string-right-trim '(#\Newline #\Return #\Space)
                                                      output)
                                   :separator '(#\Newline #\Return)))
         (directory (ignore-errors
                      (uiop:parse-native-namestring (first (last lines))
                                                    :ensure-directory t))))
    (and directory
         (uiop:absolute-pathname-p directory)
         (uiop:file-exists-p (merge-pathnames "bundle.sexp" directory))
         directory)))

(defun bundle-application (system &key (directory (uiop:getcwd)) output
                                    compression gui (cl-repo "cl-repo"))
  "Build SYSTEM's executable with `cl-repo bundle`, run in DIRECTORY, and return the
bundle's directory: the one cl-repo names, else (a cl-repo before 0.57.0) OUTPUT, or
dist/SYSTEM/, under DIRECTORY. It is the source of a :program payload; BUNDLE-MANIFEST
says what is in it. With GUI the program is one for a window: Windows opens no console
for it (cl-repo 0.57.0 or later). A command that fails or cannot be started signals
BUNDLE-FAILED (restarts RETRY, and USE-VALUE with a directory that already holds the
bundle)."
  (let* ((directory (uiop:ensure-directory-pathname directory))
         (output-directory
           (if (stringp output)
               (uiop:parse-native-namestring output :ensure-directory t)
               (uiop:ensure-directory-pathname
                (or output (format nil "dist/~A/" system)))))
         (command (bundle-command system :output output :compression compression
                                         :gui gui :cl-repo cl-repo)))
    (loop
      (multiple-value-bind (exit-code printed output) (run-command command directory)
        (when (eql 0 exit-code)
          (return (or (printed-directory output)
                      (merge-pathnames output-directory directory))))
        (restart-case (error 'bundle-failed :command command
                                            :exit-code exit-code
                                            :output printed)
          (retry ()
            :report "Run the command again.")
          (use-value (value)
            :report "Use a directory that already holds the bundle."
            :interactive (lambda () (read-value "Directory (evaluated)"))
            (return value)))))))
