(in-package #:app-package-protocol)

;;; Every icon size comes from the one source set, through image-protocol. The
;;; user loads a PNG codec (image-backend-lisp or image-backend-stb).

(defun icon-source-octets (source)
  (coerce (if (pathnamep source) (stack-pathlib:read-bytes source) source)
          '(simple-array (unsigned-byte 8) (*))))

(defun png-dimensions (source)
  "Width and height from SOURCE's PNG header, or NIL when it is not a PNG."
  (let ((octets (icon-source-octets source)))
    (when (eq :png (image-protocol:sniff-format octets))
      (image-protocol:peek-dimensions :png octets))))

(defun icon-source-image (source)
  (image-protocol:decode-image (icon-source-octets source)))

(defun icon-source-side (source)
  "The side of SOURCE. One that is not a PNG is decoded, so that image-protocol
signals what is wrong with it."
  (or (png-dimensions source)
      (image-protocol:image-width (icon-source-image source))))

(defun icon-set-largest-size (icon-set)
  "The side of ICON-SET's largest source, in pixels."
  (reduce #'max (icon-set-sources icon-set) :key #'icon-source-side))

(defun best-icon-source (icon-set size)
  "The smallest source of at least SIZE, else the largest; and its side."
  (let* ((sides (loop for source in (icon-set-sources icon-set)
                      collect (cons (icon-source-side source) source)))
         (by-side (sort sides #'< :key #'car))
         (best (or (find size by-side :key #'car :test #'<=)
                   (first (last by-side)))))
    (values (cdr best) (car best))))

(defun icon-image (icon-set size)
  "A SIZE x SIZE image-protocol image: the source of that size, else the smallest
larger source resized down, else the largest one resized up."
  (check-type size (integer 1))
  (multiple-value-bind (source side) (best-icon-source icon-set size)
    (let ((image (icon-source-image source)))
      (if (= side size)
          image
          (image-protocol:resize-image image size size :filter :lanczos3)))))

(defun icon-png (icon-set size)
  "The PNG octets of ICON-IMAGE."
  (image-protocol:encode-image (icon-image icon-set size) :png))
