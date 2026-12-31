(defpackage #:app-package-protocol
  (:nicknames #:stack-app-package)
  (:use #:cl)
  (:export
   ;; description
   #:application #:make-application
   #:application-name #:application-version #:application-display-name
   #:application-identifier #:application-vendor #:application-maintainer
   #:application-license #:application-summary #:application-description
   #:application-homepage #:application-payloads #:application-entry-points
   #:application-services #:application-requirements #:application-hooks
   #:application-icons #:application-desktop-entry #:application-signing
   #:application-primary-entry-point
   #:+payload-roles+
   #:payload #:make-payload #:payload-source #:payload-role
   #:payload-destination #:payload-mode
   #:entry-point #:make-entry-point #:entry-point-name #:entry-point-executable
   #:entry-point-kind #:entry-point-arguments #:entry-point-on-path
   #:icon-set #:make-icon-set #:icon-set-sources #:icon-set-largest-size
   #:icon-image #:icon-png
   #:desktop-entry #:make-desktop-entry #:desktop-entry-name
   #:desktop-entry-comment #:desktop-entry-categories #:desktop-entry-keywords
   #:desktop-entry-mime-types #:desktop-entry-url-schemes
   #:desktop-entry-autostart
   #:service #:make-service #:service-name #:service-description
   #:service-entry-point #:service-arguments #:service-scope #:service-start
   #:service-restart #:service-restart-delay #:service-user
   #:service-environment #:service-working-directory #:service-after
   #:service-log
   #:requirement #:make-requirement #:requirement-format #:requirement-name
   #:requirement-version
   #:hook #:make-hook #:hook-phase #:hook-shell #:hook-script
   #:signing #:make-signing #:signing-identity #:signing-options
   ;; features
   #:application-features
   ;; backends
   #:package-backend #:backend-architecture #:backend-format #:backend-os
   #:backend-capabilities #:role-directory
   #:application-problems #:unsupported-features #:validate-application
   #:stage-application #:stage-payloads #:package-file-name #:build-package
   #:sign-package
   ;; install tree
   #:install-tree #:make-install-tree #:tree-add-file #:tree-add-directory
   #:tree-entries #:tree-entry #:tree-entry-path #:tree-entry-type
   #:tree-entry-mode #:tree-entry-size #:tree-entry-octets
   #:tree-file-string #:tree-archive-entries #:write-tree
   ;; result
   #:package-result #:make-package-result #:package-result-path
   #:package-result-application #:package-result-backend
   #:package-result-format #:package-result-paths #:package-result-size
   #:package-result-checksum
   ;; image building (system app-package-protocol/bundle)
   #:bundle-command #:bundle-application
   ;; conditions
   #:app-package-error
   #:invalid-application #:invalid-application-problems
   #:invalid-application-application #:invalid-application-backend
   #:application-problem #:problem-kind #:problem-subject #:problem-message
   #:unsupported-feature #:unsupported-feature-name
   #:unsupported-feature-subject #:unsupported-feature-backend
   #:unsupported-feature-reason
   #:invalid-tree-path #:duplicate-tree-path #:tree-path-error-path
   #:missing-payload-source #:missing-payload-source-payload
   #:package-exists #:package-exists-path
   #:package-unsupported-operation #:unsupported-operation-name
   #:unsupported-operation-backend
   #:bundle-failed #:bundle-failed-command #:bundle-failed-exit-code
   #:bundle-failed-output
   ;; restart name of bundle-application (ASDF's convention)
   #:retry
   #:entry-point-path
   #:bundle-manifest
   #:entry-point-bundle
   #:invalid-bundle-manifest
   #:invalid-bundle-manifest-path
   #:invalid-bundle-manifest-reason))
