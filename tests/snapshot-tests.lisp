(in-package #:morphenator-core-tests)

(in-suite morphenator-core-suite)

(test color-parsing-and-cache
  (clear-rgba-cache)
  (is (= 4 (length (rgba-for-color "cornflower blue"))))
  (is (= 4 (length (rgba-for-color "#ff00aa"))))
  (is (= 4 (length (rgba-for-color "#0f8"))))
  (is (= 4 (length (rgba-for-color "#11223380"))))
  (signals error (rgba-for-color "not-a-real-color"))
  (signals error (rgba-for-color "#12345")))

(test damage-rect-normalization-and-clamping
  (is (equal '(:x 10 :y 20 :w 30 :h 40)
             (normalize-damage-rect '(10 20 30 40))))
  (is (null (normalize-damage-rect '(:x 0 :y 0 :w 0 :h 10))))
  (is (equal '(:x 0 :y 10 :w 20 :h 30)
             (clamp-damage-rect '(:x -10 :y 10 :w 30 :h 30) 20 50)))
  (is (equal '(:x 5 :y 5 :w 25 :h 35)
             (bounding-damage-rect '((:x 5 :y 10 :w 10 :h 20)
                                     (:x 15 :y 5 :w 15 :h 35))))))

(defclass recording-headless-host (headless-host)
  ((seen-rects :initform nil :accessor recording-host-seen-rects)))

(defmethod request-redraw ((h recording-headless-host) &optional damage-rects)
  (setf (recording-host-seen-rects h) damage-rects)
  (call-next-method))

(test headless-host-damage-flush
  (let ((host (make-instance 'recording-headless-host :width 320 :height 240)))
    (is (not (has-pending-damage-p host)))
    (note-damage host '(10 20 50 60))
    (is (has-pending-damage-p host))
    (flush-damage host)
    (is (not (has-pending-damage-p host)))
    (is (equal '((:x 10 :y 20 :w 50 :h 60))
               (recording-host-seen-rects host)))
    (multiple-value-bind (latched full-p) (consume-frame-damage host)
      (is (equal '((:x 10 :y 20 :w 50 :h 60)) latched))
      (is (not full-p)))
    (latch-frame-damage host nil)
    (multiple-value-bind (latched full-p) (consume-frame-damage host)
      (is (null latched))
      (is-true full-p))))

(test offscreen-snapshot-writes-png
  (let ((png-path (merge-pathnames
                   (format nil "mc-snapshot-test-~D.png" (get-universal-time))
                   (uiop:temporary-directory))))
    (unwind-protect
         (let ((written (capture-snapshot
                         (lambda (_surface w h)
                           (declare (ignore _surface))
                           (is (not (null (active-cairo-context))))
                           (set-rgba "cornflower blue")
                           (cairo:rectangle 0 0 w h)
                           (cairo:fill-path)
                           (set-rgba "yellow")
                           (cairo:rectangle 20 20 (- w 40) (- h 40))
                           (cairo:fill-path))
                         :width 160
                         :height 120
                         :png-path png-path)))
           (is (not (null written)))
           (is (not (null (probe-file written))))
           (is (> (file-length (open written :direction :input :element-type '(unsigned-byte 8))) 0)))
      (when (probe-file png-path)
        (delete-file png-path)))))

(test latch-frame-damage-preserves-on-invalid-input
  (let ((host (make-instance 'mc:headless-host)))
    (mc:latch-frame-damage host '((:x 10 :y 20 :w 30 :h 40)))
    ;; Invalid/empty non-nil input should not wipe previously latched damage
    (mc:latch-frame-damage host '((:x 0 :y 0 :w 0 :h 0)))
    (is (equal '((:x 10 :y 20 :w 30 :h 40))
               (mc:frame-damage-rects host)))
    (is (null (mc:frame-full-redraw-p host)))
    ;; NIL triggers full redraw and clears partial rects
    (mc:latch-frame-damage host nil)
    (is (eq t (mc:frame-full-redraw-p host)))
    (is (null (mc:frame-damage-rects host)))))

(test normalize-damage-rect-zero-x
  (is (equal '(:x 0 :y 5 :w 10 :h 10)
             (mc:normalize-damage-rect '(:x 0 :y 5 :w 10 :h 10)))))

(test with-damage-clip-no-context-and-invalid-rects
  (let ((ran nil))
    (mc:with-damage-clip ('((:x 0 :y 0 :w 0 :h 0)))
      (setf ran :invalid))
    (is (eq :invalid ran))
    (mc:with-offscreen-surface (surface 100 100)
      (declare (ignore surface))
      (mc:with-damage-clip ('((:x 0 :y 0 :w 0 :h 0)))
        (setf ran :clipped-invalid))
      (is (eq :clipped-invalid ran))
      (mc:with-damage-clip ('((:x 10 :y 10 :w 20 :h 20)))
        (setf ran :clipped-valid))
      (is (eq :clipped-valid ran)))))
