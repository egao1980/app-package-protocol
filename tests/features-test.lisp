(in-package #:app-package-protocol/tests)

(defun full-application (directory)
  "A description that uses every feature. Returns it and its parts."
  (let* ((gui (make-entry-point :name "hello" :executable "hello" :kind :gui))
         (cli (make-entry-point :name "helloctl" :executable "hello"
                                :arguments '("--ctl") :on-path t))
         (icons (make-icon-set :sources (list (png 64))))
         (desktop (make-desktop-entry :categories '("Utility")
                                      :mime-types '("text/x-hello")
                                      :url-schemes '("hello")
                                      :autostart t))
         (daemon (make-service :name "hello-daemon" :entry-point "hello"
                               :arguments '("--serve") :restart :on-failure
                               :restart-delay 5 :user "hello"
                               :environment '(("HELLO_MODE" . "daemon"))
                               :working-directory :data :after '(:network)
                               :log '(:file "daemon.log")))
         (agent (make-service :name "hello-agent" :entry-point "hello"
                              :scope :user))
         (requirement (make-requirement :format :deb :name "libc6"))
         (hook (make-hook :phase :post-install :shell :sh :script "true"))
         (signing (make-signing
                   :identity (stack-secrets:make-secret-ref :name "sign"
                                                            :key "id"))))
    (values (simple-application directory
                                :entry-points (list gui cli) :icons icons
                                :desktop-entry desktop
                                :services (list daemon agent)
                                :requirements (list requirement)
                                :hooks (list hook) :signing signing)
            (list :gui gui :cli cli :icons icons :desktop desktop
                  :daemon daemon :agent agent :requirement requirement
                  :hook hook :signing signing))))

(defparameter *all-features-in-order*
  '(:gui-entry-point :commands-on-path :icons :desktop-entry
    :file-associations :url-schemes :autostart :service-system-scope
    :service-user-scope :service-restart :service-restart-delay
    :service-user-account :service-environment :service-working-directory
    :service-dependencies :service-log-file :os-requirements :install-hooks
    :signing))

(defun all-features-except (&rest features)
  (remove-if (lambda (feature) (member feature features))
             *all-features-in-order*))

(deftest features-of-a-description
  (with-fixture (dir temp-dir)
    (make-dist dir)
    (multiple-value-bind (app parts) (full-application dir)
      (let ((features (application-features app)))
        (ok (equal *all-features-in-order* (mapcar #'car features)))
        (flet ((subject (feature) (cdr (assoc feature features))))
          (ok (eq (getf parts :gui) (subject :gui-entry-point)))
          (ok (eq (getf parts :cli) (subject :commands-on-path)))
          (ok (eq (getf parts :icons) (subject :icons)))
          (ok (eq (getf parts :desktop) (subject :url-schemes)))
          (ok (eq (getf parts :daemon) (subject :service-system-scope)))
          (ok (eq (getf parts :agent) (subject :service-user-scope)))
          (ok (eq (getf parts :daemon) (subject :service-log-file)))
          (ok (eq (getf parts :requirement) (subject :os-requirements)))
          (ok (eq (getf parts :hook) (subject :install-hooks)))
          (ok (eq (getf parts :signing) (subject :signing))))))
    (let* ((app (simple-application dir))
           (features (application-features app)))
      (ok (equal '(:console-entry-point) (mapcar #'car features)))
      (ok (eq (application-primary-entry-point app) (cdr (first features)))))))

(deftest unsupported-features-are-the-used-ones-the-backend-lacks
  (with-fixture (dir temp-dir)
    (make-dist dir)
    (let* ((app (full-application dir))
           (backend (make-instance 'test-backend
                                   :capabilities '(:gui-entry-point :icons
                                                   :desktop-entry)))
           (unsupported (unsupported-features app backend)))
      (ok (equal (all-features-except :gui-entry-point :icons :desktop-entry)
                 (names unsupported #'unsupported-feature-name))
          "in the order of application-features")
      (ok (every (lambda (c) (typep c 'unsupported-feature)) unsupported))
      (ok (every (lambda (c) (typep c 'warning)) unsupported))
      (ok (notany (lambda (c) (typep c 'error)) unsupported))
      (let ((autostart (find :autostart unsupported
                             :key #'unsupported-feature-name)))
        (ok (eq backend (unsupported-feature-backend autostart)))
        (ok (eq (application-desktop-entry app)
                (unsupported-feature-subject autostart)))
        (ok (search "autostart" (string-downcase (princ-to-string autostart)))
            "the report names the feature"))
      (ok (null (unsupported-features app (make-instance 'test-backend)))))))

(deftest problems-that-do-not-depend-on-the-target
  (with-fixture (dir temp-dir)
    (make-dist dir)
    (let ((backend (make-instance 'test-backend)))
      (flet ((kinds (app &optional (backend backend))
               (names (application-problems app backend) #'problem-kind))
             (problem (kind app)
               (find kind (application-problems app backend)
                     :key #'problem-kind)))
        (ok (null (kinds (simple-application dir))) "a clean description")
        (ok (equal '(:missing-entry-point)
                   (kinds (simple-application dir :entry-points '()))))
        (let* ((entry (make-entry-point :name "x" :executable "nope"))
               (app (simple-application dir :entry-points (list entry))))
          (ok (equal '(:missing-executable) (kinds app)))
          (ok (eq entry (problem-subject (problem :missing-executable app))))
          (ok (stringp (problem-message (problem :missing-executable app))))
          (ok (typep (problem :missing-executable app) 'app-package-error)))
        (let* ((service (make-service :name "s" :entry-point "ghost"))
               (app (simple-application dir :services (list service))))
          (ok (equal '(:unknown-entry-point) (kinds app)))
          (ok (eq service (problem-subject (problem :unknown-entry-point app)))))
        (let ((app (simple-application
                    dir
                    :payloads (list (make-payload
                                     :source (merge-pathnames "dist/" dir)
                                     :role :program)
                                    (make-payload :source "one" :role :resource
                                                  :destination "a.txt")
                                    (make-payload :source "two" :role :resource
                                                  :destination "a.txt")))))
          (ok (equal '(:duplicate-destination) (kinds app)))
          (ok (equal "opt/app/share/a.txt"
                     (problem-subject (problem :duplicate-destination app)))))
        (let* ((missing (make-payload :source (merge-pathnames "absent/" dir)
                                      :role :resource))
               (app (simple-application
                     dir
                     :payloads (list (make-payload
                                      :source (merge-pathnames "dist/" dir)
                                      :role :program)
                                     missing))))
          (ok (equal '(:missing-source) (kinds app)))
          (ok (eq missing (problem-subject (problem :missing-source app)))))
        (ok (equal '(:bad-icon)
                   (kinds (simple-application
                           dir :icons (make-icon-set
                                       :sources (list (png 8 4))))))
            "an icon source that is not square")
        (ok (equal '(:bad-icon)
                   (kinds (simple-application
                           dir :icons (make-icon-set
                                       :sources (list (ascii "not a png")))))))
        (ok (equal '(:missing-vendor)
                   (kinds (make-application
                           :name "hello" :version "1"
                           :payloads (list (make-payload
                                            :source (merge-pathnames "dist/" dir)
                                            :role :program))
                           :entry-points (list (make-entry-point
                                                :name "hello"
                                                :executable "hello")))))
            "a backend's own problems are appended")))))

(deftest windows-executables-have-the-exe-suffix
  (with-fixture (dir temp-dir)
    (write-file dir "dist/hello.exe" "MZ")
    (let ((app (simple-application dir)))
      (ok (null (application-problems app (make-instance 'test-windows-backend))))
      (ok (equal '(:missing-executable)
                 (names (application-problems app (make-instance 'test-backend))
                        #'problem-kind))))))

(deftest validate-warns-then-refuses
  (with-fixture (dir temp-dir)
    (make-dist dir)
    (ok (eq t (validate-application (simple-application dir)
                                    (make-instance 'test-backend))))
    (let ((warned '())
          (backend (make-instance 'test-backend
                                  :capabilities '(:gui-entry-point :icons))))
      (let ((result (handler-bind ((unsupported-feature
                                     (lambda (c)
                                       (push (unsupported-feature-name c) warned)
                                       (muffle-warning c))))
                      (validate-application (full-application dir) backend))))
        (ok (eq t result) "unsupported features are warnings only")
        (ok (equal (all-features-except :gui-entry-point :icons)
                   (reverse warned)))))
    (let ((app (simple-application dir :entry-points '()))
          (backend (make-instance 'test-backend)))
      (ok (signals (setf *sink* (validate-application app backend))
                   'invalid-application))
      (ok (signals (setf *sink* (validate-application app backend))
                   'app-package-error))
      (let* ((seen nil)
             (result (handler-bind ((invalid-application
                                      (lambda (c)
                                        (setf seen c)
                                        (continue c))))
                       (validate-application app backend))))
        (ok (null result) "continue returns NIL")
        (ok (equal '(:missing-entry-point)
                   (names (invalid-application-problems seen) #'problem-kind)))
        (ok (eq app (invalid-application-application seen)))
        (ok (eq backend (invalid-application-backend seen)))
        (ok (search "hello" (princ-to-string seen))
            "the report names the application")))))
