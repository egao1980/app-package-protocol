(in-package #:app-package-protocol)

;;; The description of an application: plain objects made by keyword
;;; constructors, not changed afterwards. A value of the wrong type is a
;;; TYPE-ERROR at construction.

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defparameter +payload-roles+
    '(:program :library :helper :resource :documentation :license
      :configuration :data)
    "What a payload's files are for. A backend maps each to a directory."))

(defun package-name-string-p (string)
  "True when STRING matches [a-z0-9][a-z0-9+.-]+ (Debian's rule, the strictest)."
  (flet ((alphanumeric (char)
           (or (char<= #\a char #\z) (char<= #\0 char #\9))))
    (and (> (length string) 1)
         (alphanumeric (char string 0))
         (every (lambda (char) (or (alphanumeric char) (find char "+.-")))
                string))))

(deftype package-name-string ()
  '(and string (satisfies package-name-string-p)))

(deftype payload-role () `(member ,@+payload-roles+))

(deftype octets () '(vector (unsigned-byte 8)))

(deftype file-mode () '(integer 0 #o7777))

(deftype environment-binding () '(cons string string))

(deftype service-log-target ()
  '(or (eql :default) (cons (eql :file) (cons string null))))

(defun check-elements (list type)
  "Signal a TYPE-ERROR unless LIST is a list of TYPE objects."
  (check-type list list)
  (dolist (element list)
    (unless (typep element type)
      (error 'type-error :datum element :expected-type type))))

;;; Payloads

(defclass payload ()
  ((source :initarg :source :reader payload-source)
   (role :initarg :role :reader payload-role)
   (destination :initarg :destination :reader payload-destination)
   (mode :initarg :mode :reader payload-mode))
  (:documentation "Files of one role. See MAKE-PAYLOAD."))

(defun directory-source-p (source)
  "True when SOURCE is a directory: a pathname without a name."
  (and (pathnamep source) (null (pathname-name source))))

(defun source-file-name (source)
  "The name and type of the file pathname SOURCE, as the OS writes them."
  (uiop:native-namestring
   (make-pathname :name (pathname-name source) :type (pathname-type source))))

(defun make-payload (&key source (role :resource) destination mode)
  "Files for the package. SOURCE is a directory pathname (every file below it), a
file pathname, or octets or a string (literal content, never a path). ROLE is one
of +PAYLOAD-ROLES+. DESTINATION is a path under the role's directory: a directory
for a directory source (default \"\"), else the file's path (default the source
file's name; literal content needs one). MODE defaults to #o755 for :program,
:library and :helper, else to #o644."
  (check-type source (or pathname string octets))
  (check-type role payload-role)
  (check-type mode (or null file-mode))
  (when (and (null destination) (pathnamep source))
    (setf destination
          (if (directory-source-p source) "" (source-file-name source))))
  (check-type destination string)
  (make-instance 'payload
                 :source source :role role :destination destination
                 :mode (or mode
                           (if (member role '(:program :library :helper))
                               #o755
                               #o644))))

;;; Entry points

(defclass entry-point ()
  ((name :initarg :name :reader entry-point-name)
   (executable :initarg :executable :reader entry-point-executable)
   (kind :initarg :kind :reader entry-point-kind)
   (arguments :initarg :arguments :reader entry-point-arguments)
   (on-path :initarg :on-path :reader entry-point-on-path))
  (:documentation "A way to start the application. See MAKE-ENTRY-POINT."))

(defun make-entry-point (&key name executable (kind :console) arguments on-path)
  "The command NAME: EXECUTABLE (a path under the :program directory, without
.exe) with ARGUMENTS, a list of strings. KIND is :console or :gui. With ON-PATH
the package makes NAME a command of the shell."
  (check-type name string)
  (check-type executable string)
  (check-type kind (member :console :gui))
  (check-elements arguments 'string)
  (make-instance 'entry-point :name name :executable executable :kind kind
                              :arguments arguments :on-path on-path))

;;; Icons

(defclass icon-set ()
  ((sources :initarg :sources :reader icon-set-sources))
  (:documentation "One picture in one or more sizes. See MAKE-ICON-SET."))

(defun make-icon-set (&key sources)
  "An icon from SOURCES, a non-empty list of square PNGs (pathnames or octets) of
any sizes. ICON-IMAGE and ICON-PNG make every other size from them."
  (check-type sources cons)
  (check-elements sources '(or pathname octets))
  (make-instance 'icon-set :sources sources))

;;; Desktop entry

(defclass desktop-entry ()
  ((name :initarg :name :reader desktop-entry-name)
   (comment :initarg :comment :reader desktop-entry-comment)
   (categories :initarg :categories :reader desktop-entry-categories)
   (keywords :initarg :keywords :reader desktop-entry-keywords)
   (mime-types :initarg :mime-types :reader desktop-entry-mime-types)
   (url-schemes :initarg :url-schemes :reader desktop-entry-url-schemes)
   (autostart :initarg :autostart :reader desktop-entry-autostart))
  (:documentation "The application in the desktop's menus. See
MAKE-DESKTOP-ENTRY."))

(defun make-desktop-entry (&key name comment categories keywords mime-types
                             url-schemes autostart)
  "How the desktop shows the primary entry point. NAME NIL means the
application's display name, COMMENT NIL its summary. CATEGORIES, KEYWORDS,
MIME-TYPES and URL-SCHEMES are lists of strings. AUTOSTART: start at login."
  (check-type name (or null string))
  (check-type comment (or null string))
  (check-elements categories 'string)
  (check-elements keywords 'string)
  (check-elements mime-types 'string)
  (check-elements url-schemes 'string)
  (make-instance 'desktop-entry
                 :name name :comment comment :categories categories
                 :keywords keywords :mime-types mime-types
                 :url-schemes url-schemes :autostart autostart))

;;; Services

(defclass service ()
  ((name :initarg :name :reader service-name)
   (description :initarg :description :reader service-description)
   (entry-point :initarg :entry-point :reader service-entry-point)
   (arguments :initarg :arguments :reader service-arguments)
   (scope :initarg :scope :reader service-scope)
   (start :initarg :start :reader service-start)
   (restart :initarg :restart :reader service-restart)
   (restart-delay :initarg :restart-delay :reader service-restart-delay)
   (user :initarg :user :reader service-user)
   (environment :initarg :environment :reader service-environment)
   (working-directory :initarg :working-directory
                      :reader service-working-directory)
   (after :initarg :after :reader service-after)
   (log :initarg :log :reader service-log))
  (:documentation "A program the OS keeps running. See MAKE-SERVICE."))

(defun make-service (&key name description entry-point arguments (scope :system)
                       (start :auto) (restart :never) restart-delay user
                       environment working-directory after (log :default))
  "The service NAME runs the entry point named ENTRY-POINT with ARGUMENTS.
SCOPE is :system or :user. START is :auto (at boot, or at login for :user) or
:manual. RESTART is :never, :on-failure or :always, after RESTART-DELAY seconds.
USER is an account name, ENVIRONMENT an alist of strings, WORKING-DIRECTORY a
role. AFTER lists what must be up first; :network is the one portable name. LOG
is :default or (:file \"name.log\")."
  (check-type name string)
  (check-type description (or null string))
  (check-type entry-point string)
  (check-elements arguments 'string)
  (check-type scope (member :system :user))
  (check-type start (member :auto :manual))
  (check-type restart (member :never :on-failure :always))
  (check-type restart-delay (or null (real 0)))
  (check-type user (or null string))
  (check-elements environment 'environment-binding)
  (check-type working-directory (or null payload-role))
  (check-elements after '(or keyword string))
  (check-type log service-log-target)
  (make-instance 'service
                 :name name :description description :entry-point entry-point
                 :arguments arguments :scope scope :start start
                 :restart restart :restart-delay restart-delay :user user
                 :environment environment :working-directory working-directory
                 :after after :log log))

;;; Requirements and hooks

(defclass requirement ()
  ((format :initarg :format :reader requirement-format)
   (name :initarg :name :reader requirement-name)
   (version :initarg :version :reader requirement-version))
  (:documentation "A package of the OS that this one needs. See
MAKE-REQUIREMENT."))

(defun make-requirement (&key format name version)
  "The package NAME, for the backend whose BACKEND-FORMAT is FORMAT; others ignore
it. VERSION is a relation such as \">= 3.24\", or NIL."
  (check-type format keyword)
  (check-type name string)
  (check-type version (or null string))
  (make-instance 'requirement :format format :name name :version version))

(defclass hook ()
  ((phase :initarg :phase :reader hook-phase)
   (shell :initarg :shell :reader hook-shell)
   (script :initarg :script :reader hook-script))
  (:documentation "A script run at installation or removal. See MAKE-HOOK."))

(defun make-hook (&key phase shell script)
  "Run SCRIPT (text) with SHELL (:sh or :powershell) at PHASE: :pre-install,
:post-install, :pre-remove or :post-remove."
  (check-type phase (member :pre-install :post-install :pre-remove :post-remove))
  (check-type shell (member :sh :powershell))
  (check-type script string)
  (make-instance 'hook :phase phase :shell shell :script script))

;;; Signing

(defclass signing ()
  ((identity :initarg :identity :reader signing-identity)
   (options :initarg :options :reader signing-options))
  (:documentation "Who signs the package. See MAKE-SIGNING."))

(defun make-signing (&key identity options)
  "Sign as IDENTITY, a STACK-SECRETS:SECRET-REF: a reference, never key material.
OPTIONS is a plist for the backend."
  (check-type identity stack-secrets:secret-ref)
  (check-type options list)
  (make-instance 'signing :identity identity :options options))

;;; The application

(defclass application ()
  ((name :initarg :name :reader application-name)
   (version :initarg :version :reader application-version)
   (display-name :initarg :display-name :reader application-display-name)
   (identifier :initarg :identifier :reader application-identifier)
   (vendor :initarg :vendor :reader application-vendor)
   (maintainer :initarg :maintainer :reader application-maintainer)
   (license :initarg :license :reader application-license)
   (summary :initarg :summary :reader application-summary)
   (description :initarg :description :reader application-description)
   (homepage :initarg :homepage :reader application-homepage)
   (payloads :initarg :payloads :reader application-payloads)
   (entry-points :initarg :entry-points :reader application-entry-points)
   (services :initarg :services :reader application-services)
   (requirements :initarg :requirements :reader application-requirements)
   (hooks :initarg :hooks :reader application-hooks)
   (icons :initarg :icons :reader application-icons)
   (desktop-entry :initarg :desktop-entry :reader application-desktop-entry)
   (signing :initarg :signing :reader application-signing))
  (:documentation "An application as every backend sees it. See
MAKE-APPLICATION."))

(defun make-application (&key name version (display-name name) identifier vendor
                           maintainer license summary description homepage
                           payloads entry-points services requirements hooks
                           icons desktop-entry signing)
  "Describe an application. NAME ([a-z0-9][a-z0-9+.-]+) and VERSION are required
strings. DISPLAY-NAME defaults to NAME. IDENTIFIER (reverse DNS), VENDOR,
MAINTAINER, LICENSE, SUMMARY, DESCRIPTION and HOMEPAGE are strings or NIL.
PAYLOADS, ENTRY-POINTS (the first is the primary one), SERVICES, REQUIREMENTS and
HOOKS are lists of those objects; ICONS is an ICON-SET, DESKTOP-ENTRY a
DESKTOP-ENTRY and SIGNING a SIGNING, or NIL."
  (check-type name package-name-string)
  (check-type version string)
  (check-type display-name string)
  (check-type identifier (or null string))
  (check-type vendor (or null string))
  (check-type maintainer (or null string))
  (check-type license (or null string))
  (check-type summary (or null string))
  (check-type description (or null string))
  (check-type homepage (or null string))
  (check-elements payloads 'payload)
  (check-elements entry-points 'entry-point)
  (check-elements services 'service)
  (check-elements requirements 'requirement)
  (check-elements hooks 'hook)
  (check-type icons (or null icon-set))
  (check-type desktop-entry (or null desktop-entry))
  (check-type signing (or null signing))
  (make-instance 'application
                 :name name :version version :display-name display-name
                 :identifier identifier :vendor vendor :maintainer maintainer
                 :license license :summary summary :description description
                 :homepage homepage :payloads payloads
                 :entry-points entry-points :services services
                 :requirements requirements :hooks hooks :icons icons
                 :desktop-entry desktop-entry :signing signing))

(defun application-primary-entry-point (application)
  "The first entry point of APPLICATION, or NIL."
  (first (application-entry-points application)))

;;; Reports

(defun subject-label (subject)
  "SUBJECT (part of a description, or a path) in words, for reports."
  (typecase subject
    (application (format nil "application ~A" (application-name subject)))
    (entry-point (format nil "entry point ~A" (entry-point-name subject)))
    (service (format nil "service ~A" (service-name subject)))
    (requirement (format nil "requirement ~A" (requirement-name subject)))
    (hook (format nil "~(~A~) hook" (hook-phase subject)))
    (payload (format nil "~(~A~) payload ~S" (payload-role subject)
                     (payload-destination subject)))
    ((or string pathname) (format nil "~A" subject))
    (octets (format nil "~D octets" (length subject)))
    (t (string-downcase (type-of subject)))))
