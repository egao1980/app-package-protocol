(in-package #:app-package-protocol/tests)

(deftest memory-round-trip
  (let ((backend (make-memory-backend)))
    (ok (eql 1 (store backend "a" 1)))
    (ok (eql 1 (fetch backend "a")))))

(deftest missing-key
  (let ((backend (make-memory-backend)))
    (ok (signals (fetch backend "nope") 'app-package-not-found))
    (ok (typep (make-condition 'app-package-not-found :key "k") 'app-package-error))
    (testing "the use-value restart supplies a value"
      (ok (eq :default
              (handler-bind ((app-package-not-found
                                (lambda (c)
                                  (declare (ignore c))
                                  (use-value :default))))
                (fetch backend "nope")))))))
