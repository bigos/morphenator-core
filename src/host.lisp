(declaim (optimize (speed 1) (safety 3) (debug 3)))

(in-package #:morphenator-core)

(defparameter *default-host* nil
  "Default display host used when no explicit host is supplied.")

(defclass/std display-host ()
  ((width :std 600)
   (height :std 400)
   (damage-rects :std '())
   (active-damage-rects :std '())
   (frame-damage-rects :std '())
   (frame-full-redraw-p :std nil)
   (draw-fn :std nil)
   (event-fn :std nil)))

(defclass/std headless-host (display-host)
  ())

(defgeneric host-width (host)
  (:documentation "Return the current display width for HOST.")
  (:method ((host display-host))
    (width host)))

(defgeneric host-height (host)
  (:documentation "Return the current display height for HOST.")
  (:method ((host display-host))
    (height host)))

(defun host-dimensions (host)
  "Return (VALUES width height) for HOST."
  (values (host-width host) (host-height host)))

(defgeneric set-host-dimensions (host width height)
  (:method ((host display-host) width height)
    (setf (width host) width
          (height host) height)
    (values width height)))

(defun normalize-damage-rect (rect)
  "Normalize RECT (a plist (:x ... :y ... :w ... :h ...) or list (x y w h))
into (:x X :y Y :w W :h H) with numeric X, Y and positive W, H, or return NIL."
  (cond
    ((and (listp rect) (keywordp (car rect)) (getf rect :x))
     (let ((x (getf rect :x))
           (y (getf rect :y))
           (w (getf rect :w))
           (h (getf rect :h)))
       (when (and (realp x) (realp y) (realp w) (realp h)
                  (> w 0) (> h 0))
         (list :x x :y y :w w :h h))))
    ((and (listp rect) (= (length rect) 4) (every #'realp rect))
     (destructuring-bind (x y w h) rect
       (when (and (> w 0) (> h 0))
         (list :x x :y y :w w :h h))))
    (t nil)))

(defun normalize-damage-rects (rects)
  "Return a fresh list of normalized damage rect plists from RECTS."
  (loop for r in rects
        for norm = (normalize-damage-rect r)
        when norm collect norm))

(defun expand-damage-rect (rect pad-x &optional (pad-y pad-x))
  "Expand RECT outward by PAD-X horizontally and PAD-Y vertically while keeping W, H > 0."
  (check-type pad-x real)
  (check-type pad-y real)
  (let ((norm (normalize-damage-rect rect)))
    (when norm
      (let* ((x (- (getf norm :x) pad-x))
             (y (- (getf norm :y) pad-y))
             (w (+ (getf norm :w) (* 2 pad-x)))
             (h (+ (getf norm :h) (* 2 pad-y))))
        (when (and (> w 0) (> h 0))
          (list :x x :y y :w w :h h))))))

(defun clamp-damage-rect (rect max-w max-h)
  "Clip RECT to [0, MAX-W) x [0, MAX-H), returning a normalized rect or NIL if empty."
  (check-type max-w real)
  (check-type max-h real)
  (let ((norm (normalize-damage-rect rect)))
    (when (and norm (> max-w 0) (> max-h 0))
      (let* ((x0 (max 0 (getf norm :x)))
             (y0 (max 0 (getf norm :y)))
             (x1 (min max-w (+ (getf norm :x) (getf norm :w))))
             (y1 (min max-h (+ (getf norm :y) (getf norm :h))))
             (w (- x1 x0))
             (h (- y1 y0)))
        (when (and (> w 0) (> h 0))
          (list :x x0 :y y0 :w w :h h))))))

(defun bounding-damage-rect (rects)
  "Return a single (:x :y :w :h) rect enclosing all valid rects in RECTS, or NIL."
  (let ((valid (normalize-damage-rects rects)))
    (when valid
      (let ((min-x (loop for r in valid minimize (getf r :x)))
            (min-y (loop for r in valid minimize (getf r :y)))
            (max-x (loop for r in valid maximize (+ (getf r :x) (getf r :w))))
            (max-y (loop for r in valid maximize (+ (getf r :y) (getf r :h)))))
        (list :x min-x
              :y min-y
              :w (- max-x min-x)
              :h (- max-y min-y))))))

(defun note-damage (host damage)
  "Queue one damage rect or a list of damage rects on HOST."
  (check-type host display-host)
  (let* ((single (normalize-damage-rect damage))
         (new-rects (if single
                        (list single)
                        (normalize-damage-rects damage))))
    (when new-rects
      (setf (damage-rects host)
            (append (damage-rects host) new-rects)))
    (damage-rects host)))

(defun note-full-damage (host width height)
  "Queue a full-canvas damage rect (0, 0, WIDTH, HEIGHT) on HOST."
  (check-type host display-host)
  (note-damage host (list :x 0 :y 0 :w width :h height)))

(defun has-pending-damage-p (host)
  "Return T if HOST has queued damage rects waiting to be flushed."
  (check-type host display-host)
  (not (null (damage-rects host))))

(defun pending-damage (host)
  "Return a fresh list of queued damage rects for HOST."
  (check-type host display-host)
  (copy-list (damage-rects host)))

(defun clear-damage (host)
  "Clear queued damage rects for HOST."
  (check-type host display-host)
  (setf (damage-rects host) '())
  nil)

(defun latch-frame-damage (host &optional damage-rects)
  "Latch DAMAGE-RECTS across deferred/async draw callbacks on HOST.
When DAMAGE-RECTS is NIL, mark the next frame for a full redraw."
  (check-type host display-host)
  (let ((norm-rects (normalize-damage-rects damage-rects)))
    (if norm-rects
        (unless (frame-full-redraw-p host)
          (setf (frame-damage-rects host)
                (append (frame-damage-rects host)
                        (copy-tree norm-rects))))
        (if (null damage-rects)
            (setf (frame-full-redraw-p host) t
                  (frame-damage-rects host) '())
            (setf (frame-damage-rects host) '()))))
  (values (frame-damage-rects host) (frame-full-redraw-p host)))

(defun consume-frame-damage (host)
  "Return (VALUES rects full-redraw-p) latched for the current draw frame on HOST
and clear the latched frame state."
  (check-type host display-host)
  (let ((full-p (frame-full-redraw-p host))
        (rects (unless (frame-full-redraw-p host)
                 (frame-damage-rects host))))
    (setf (frame-full-redraw-p host) nil
          (frame-damage-rects host) '())
    (values rects full-p)))

(defgeneric request-redraw (host &optional damage-rects)
  (:documentation "Notify HOST that a redraw is requested, optionally with DAMAGE-RECTS.")
  (:method ((host display-host) &optional damage-rects)
    (latch-frame-damage host damage-rects)
    nil))

(defgeneric focus-host (host)
  (:documentation "Request input focus for HOST when supported by its backend.")
  (:method ((host display-host))
    nil))

(defgeneric flush-damage (host &optional log)
  (:documentation "Consume queued damage rects on HOST and trigger redraw.")
  (:method ((host display-host) &optional log)
    (declare (ignore log))
    (let ((rects (damage-rects host))
          (prev-active (active-damage-rects host)))
      (setf (damage-rects host) '())
      (unwind-protect
           (progn
             (when rects
               (setf (active-damage-rects host) rects))
             (request-redraw host rects))
        (setf (active-damage-rects host) prev-active)))))
