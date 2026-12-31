(in-package #:app-package-protocol)

(define-condition app-package-error (error)
  ()
  (:documentation "Base condition of app-package-protocol: handle this one to catch any
error a backend signals."))

(define-condition app-package-not-found (app-package-error)
  ((key :initarg :key :reader app-package-not-found-key))
  (:documentation "FETCH found no value for the key.")
  (:report (lambda (c s)
             (format s "app-package-protocol: no value for ~s" (app-package-not-found-key c)))))
