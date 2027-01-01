(in-package #:app-package-protocol)

;;; Building the executable with `cl-repo bundle`. The user loads a
;;; process-protocol backend.

(defun bundle-command (system &key output compression gui target miser asdf work
                                strip-level (cl-repo "cl-repo"))
  "The command line of `cl-repo bundle SYSTEM` as a list, the program CL-REPO
first. OUTPUT is the directory to write, a string (passed as it is) or a pathname.
GUI asks for a program without a console window (cl-repo 0.57.0 or later); NIL leaves
that to the system's .asd.

TARGET, an OS and architecture such as \"emscripten/wasm32\", asks for a Miser world for
the browser in place of an executable (cl-repo 0.59.0 or later). Then MISER is the
directory of a built Miser checkout, ASDF its asdf.lisp when that is somewhere else,
WORK a directory that keeps the compiled files for the next time, and STRIP-LEVEL, 0
to 4, what the world leaves out. Each path is a string or a pathname, like OUTPUT."
  (flet ((path-option (name path)
           (when path
             (list name (if (stringp path)
                            path
                            (uiop:native-namestring path))))))
    (append (list cl-repo "bundle" system)
            (path-option "--output" output)
            (when compression
              (list "--compression"))
            (when gui
              (list "--gui"))
            (when target
              (list "--target" target))
            (path-option "--miser" miser)
            (path-option "--asdf" asdf)
            (path-option "--work" work)
            (when strip-level
              (list "--strip-level" (princ-to-string strip-level))))))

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

(defun bundle-application (system &rest options
                           &key (directory (uiop:getcwd)) output compression gui
                             target miser asdf work strip-level (cl-repo "cl-repo"))
  "Build SYSTEM's program with `cl-repo bundle`, run in DIRECTORY, and return the
bundle's directory: the one cl-repo names, else (a cl-repo before 0.57.0) OUTPUT, or
dist/SYSTEM/, under DIRECTORY. It is the source of a :program payload; BUNDLE-MANIFEST
says what is in it. With GUI the program is one for a window: Windows opens no console
for it (cl-repo 0.57.0 or later). With TARGET \"emscripten/wasm32\" and the built checkout
MISER it is a world for the browser (cl-repo 0.59.0 or later); see BUNDLE-COMMAND for
this and the other options. A command that fails or cannot be started signals
BUNDLE-FAILED (restarts RETRY, and USE-VALUE with a directory that already holds the
bundle)."
  (declare (ignore compression gui target miser asdf work strip-level cl-repo))
  (let* ((directory (uiop:ensure-directory-pathname directory))
         (output-directory
           (if (stringp output)
               (uiop:parse-native-namestring output :ensure-directory t)
               (uiop:ensure-directory-pathname
                (or output (format nil "dist/~A/" system)))))
         (command (apply #'bundle-command system
                         (uiop:remove-plist-key :directory options))))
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
