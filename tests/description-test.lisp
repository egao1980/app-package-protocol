(in-package #:app-package-protocol/tests)

(deftest application-readers-and-defaults
  (let* ((entry (make-entry-point :name "hello" :executable "bin/hello"))
         (gui (make-entry-point :name "hello-gui" :executable "hello-gui"
                                :kind :gui :arguments '("--window")
                                :on-path t))
         (app (make-application :name "hello" :version "1.2.3"
                                :entry-points (list entry gui))))
    (ok (equal "hello" (application-name app)))
    (ok (equal "1.2.3" (application-version app)))
    (ok (equal "hello" (application-display-name app))
        "the display name defaults to the name")
    (ok (null (application-identifier app)))
    (ok (null (application-vendor app)))
    (ok (null (application-payloads app)))
    (ok (null (application-services app)))
    (ok (null (application-icons app)))
    (ok (null (application-signing app)))
    (ok (eq entry (application-primary-entry-point app))
        "the first entry point is the primary one")
    (ok (eq :console (entry-point-kind entry)))
    (ok (null (entry-point-on-path entry)))
    (ok (null (entry-point-arguments entry)))
    (ok (eq :gui (entry-point-kind gui)))
    (ok (equal '("--window") (entry-point-arguments gui)))
    (ok (entry-point-on-path gui))
    (ok (null (application-primary-entry-point
               (make-application :name "empty" :version "1"))))
    (ok (equal "Hello App"
               (application-display-name
                (make-application :name "hello" :version "1"
                                  :display-name "Hello App"))))))

(deftest payload-defaults
  (let ((resource (make-payload :source #p"www/"))
        (program (make-payload :source #p"dist/hello/" :role :program))
        (literal (make-payload :source "key=value" :role :configuration
                               :destination "app.conf" :mode #o600)))
    (ok (eq :resource (payload-role resource)))
    (ok (equal "" (payload-destination resource)))
    (ok (eql #o644 (payload-mode resource)))
    (ok (eql #o755 (payload-mode program)))
    (ok (eql #o755 (payload-mode (make-payload :source #p"x/" :role :library))))
    (ok (eql #o755 (payload-mode (make-payload :source #p"x/" :role :helper))))
    (ok (eql #o644 (payload-mode (make-payload :source #p"x/" :role :data))))
    (ok (eql #o600 (payload-mode literal)))
    (ok (equal "app.conf" (payload-destination literal)))
    (ok (equal "README.txt"
               (payload-destination
                (make-payload :source #p"docs/README.txt"
                              :role :documentation)))
        "a file source lands under its own name")
    (ok (equal '(:program :library :helper :resource :documentation :license
                 :configuration :data)
               +payload-roles+))))

(deftest service-and-desktop-defaults
  (let ((service (make-service :name "hello-daemon" :entry-point "hello"))
        (desktop (make-desktop-entry)))
    (ok (eq :system (service-scope service)))
    (ok (eq :auto (service-start service)))
    (ok (eq :never (service-restart service)))
    (ok (null (service-restart-delay service)))
    (ok (null (service-user service)))
    (ok (null (service-environment service)))
    (ok (null (service-working-directory service)))
    (ok (null (service-after service)))
    (ok (eq :default (service-log service)))
    (ok (null (desktop-entry-name desktop)))
    (ok (null (desktop-entry-categories desktop)))
    (ok (null (desktop-entry-autostart desktop)))
    (let ((requirement (make-requirement :format :deb :name "libc6"
                                         :version ">= 2.31"))
          (hook (make-hook :phase :post-install :shell :sh :script "true")))
      (ok (eq :deb (requirement-format requirement)))
      (ok (equal "libc6" (requirement-name requirement)))
      (ok (equal ">= 2.31" (requirement-version requirement)))
      (ok (eq :post-install (hook-phase hook)))
      (ok (eq :sh (hook-shell hook)))
      (ok (equal "true" (hook-script hook))))))

(deftest wrong-types-are-refused-at-construction
  (ok (signals (setf *sink* (make-application :name "Hello App" :version "1"))
               'type-error)
      "a name with upper case or a space")
  (ok (signals (setf *sink* (make-application :name "hello")) 'type-error)
      "no version")
  (ok (signals (setf *sink* (make-application :name "hello" :version 1))
               'type-error))
  (ok (signals (setf *sink* (make-payload :source #p"x/" :role :bogus))
               'type-error))
  (ok (signals (setf *sink* (make-payload :source "literal" :role :data))
               'error)
      "literal content needs a destination")
  (ok (signals (setf *sink* (make-entry-point :name "x" :executable "x"
                                              :kind :tui))
               'type-error))
  (ok (signals (setf *sink* (make-service :name "s" :entry-point "x"
                                          :scope :galaxy))
               'type-error))
  (ok (signals (setf *sink* (make-service :name "s" :entry-point "x"
                                          :restart :sometimes))
               'type-error))
  (ok (signals (setf *sink* (make-hook :phase :later :shell :sh :script ""))
               'type-error)))

(deftest signing-holds-a-reference-never-key-material
  (let* ((ref (stack-secrets:make-secret-ref :name "codesign" :key "identity"))
         (signing (make-signing :identity ref :options '(:hardened-runtime t))))
    (ok (eq ref (signing-identity signing)))
    (ok (equal '(:hardened-runtime t) (signing-options signing)))
    (ok (signals (setf *sink* (make-signing
                               :identity "-----BEGIN PRIVATE KEY-----"))
                 'type-error))
    (ok (signals (setf *sink* (make-signing :identity (ascii "secret")))
                 'type-error))))

(deftest icons-come-from-one-source-set
  (with-fixture (dir temp-dir)
    (let* ((file (write-file dir "icon-256.png" (png 256)))
           (icons (make-icon-set :sources (list (png 64) file))))
      (ok (= 256 (icon-set-largest-size icons)))
      (flet ((side (size)
               (let ((image (icon-image icons size)))
                 (list (image-protocol:image-width image)
                       (image-protocol:image-height image)))))
        (ok (equal '(64 64) (side 64)) "a source of that size")
        (ok (equal '(32 32) (side 32)) "down from the smallest larger source")
        (ok (equal '(128 128) (side 128)))
        (ok (equal '(256 256) (side 256)))
        (ok (equal '(512 512) (side 512)) "up from the largest source"))
      (let* ((octets (icon-png icons 48))
             (image (image-protocol:decode-image octets)))
        (ok (eq :png (image-protocol:sniff-format octets)))
        (ok (= 48 (image-protocol:image-width image)))
        (ok (= 48 (image-protocol:image-height image)))))))
