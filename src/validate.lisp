(in-package #:app-package-protocol)

;;; What is wrong with a description, and what a backend cannot express.

(defun problem (kind subject control &rest arguments)
  (make-condition 'application-problem
                  :kind kind :subject subject
                  :message (apply #'format nil control arguments)))

(defun entry-point-problems (application)
  (unless (application-entry-points application)
    (list (problem :missing-entry-point application
                   "the application has no entry point"))))

(defun executable-problems (application backend)
  (loop for entry-point in (application-entry-points application)
        unless (entry-point-path entry-point application backend)
          collect (problem :missing-executable entry-point
                           "no :program payload holds the executable ~A"
                           (entry-point-executable entry-point))))

(defun service-problems (application)
  (loop with names = (mapcar #'entry-point-name
                             (application-entry-points application))
        for service in (application-services application)
        for name = (service-entry-point service)
        unless (member name names :test #'string=)
          collect (problem :unknown-entry-point service
                           "there is no entry point named ~A" name)))

(defun destination-problems (application backend)
  (let ((counts (make-hash-table :test 'equal))
        (paths (application-files application backend)))
    (dolist (path paths)
      (incf (gethash path counts 0)))
    (loop for path in (remove-duplicates paths :test #'string= :from-end t)
          when (> (gethash path counts) 1)
            collect (problem :duplicate-destination path
                             "~D payload files land on this path"
                             (gethash path counts)))))

(defun source-problems (application)
  (loop for payload in (application-payloads application)
        for source = (payload-source payload)
        unless (source-present-p source)
          collect (problem :missing-source payload "~A does not exist" source)))

(defun square-png-p (source)
  (and (source-present-p source)
       (multiple-value-bind (width height) (png-dimensions source)
         (and width (= width height)))))

(defun icon-problems (application)
  (let ((icons (application-icons application)))
    (loop for source in (and icons (icon-set-sources icons))
          unless (square-png-p source)
            collect (problem :bad-icon source "not a square PNG"))))

;;; Specialised on APPLICATION too, so that this method is more specific than a
;;; backend's (T BACKEND) one and APPEND puts its problems first.
(defmethod application-problems append ((application application)
                                        (backend package-backend))
  (append (entry-point-problems application)
          (executable-problems application backend)
          (service-problems application)
          (destination-problems application backend)
          (source-problems application)
          (icon-problems application)))

(defmethod unsupported-features (application (backend package-backend))
  (loop with capabilities = (backend-capabilities backend)
        for (feature . subject) in (application-features application)
        unless (member feature capabilities)
          collect (make-condition 'unsupported-feature
                                  :name feature :subject subject
                                  :backend backend
                                  :reason "the format cannot express it")))

(defmethod validate-application (application (backend package-backend))
  (mapc #'warn (unsupported-features application backend))
  (let ((problems (application-problems application backend)))
    (if (null problems)
        t
        (restart-case (error 'invalid-application
                             :problems problems :application application
                             :backend backend)
          (continue ()
            :report "Go on in spite of the problems."
            nil)))))
