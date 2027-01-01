(declaim (optimize (speed 1) (safety 3) (debug 3)))

(in-package #:morphenator-core)

(defparameter *image-surface-cache* (make-hash-table :test #'equal)
  "Cache mapping normalized PNG file paths to loaded Cairo image surfaces.")

(defun active-cairo-context ()
  "Return the active Cairo context when drawing, or NIL."
  (and (boundp 'cairo:*context*) cairo:*context*))

(defmacro with-cairo-save-on ((context) &body body)
  "Save the Cairo state of CONTEXT, run BODY, and restore CONTEXT on exit.
CONTEXT is evaluated once and rebound to CAIRO:*CONTEXT* around SAVE,
the clip application, and RESTORE, so that BODY rebinding CAIRO:*CONTEXT*
(such as via WITH-OFFSCREEN-SURFACE) cannot corrupt CONTEXT's state stack."
  (let ((ctx-sym (gensym "CTX")))
    `(let ((,ctx-sym ,context))
       (when ,ctx-sym
         (let ((cairo:*context* ,ctx-sym))
           (cairo:save)))
       (unwind-protect
            (progn ,@body)
         (when ,ctx-sym
           (let ((cairo:*context* ,ctx-sym))
             (cairo:restore)))))))

(defmacro with-clip-rect ((x y width height) &body body)
  "Clip drawing in the current Cairo context to (X, Y, WIDTH, HEIGHT) for BODY.
No-op when there is no active Cairo context."
  (let ((gx (gensym "X"))
        (gy (gensym "Y"))
        (gw (gensym "W"))
        (gh (gensym "H"))
        (ctx (gensym "CTX")))
    `(let ((,gx ,x)
           (,gy ,y)
           (,gw ,width)
           (,gh ,height)
           (,ctx (active-cairo-context)))
       (if ,ctx
           (with-cairo-save-on (,ctx)
             (let ((cairo:*context* ,ctx))
               (cairo:rectangle ,gx ,gy ,gw ,gh)
               (cairo:clip))
             ,@body)
           (progn ,@body)))))

(defun %apply-normalized-damage-clip (valid-rects)
  "Add pre-normalized VALID-RECTS to the active Cairo path and clip to them.
Assumes VALID-RECTS is non-empty and CAIRO:*CONTEXT* is bound."
  (dolist (r valid-rects)
    (cairo:rectangle (getf r :x)
                     (getf r :y)
                     (getf r :w)
                     (getf r :h)))
  (cairo:clip)
  t)

(defun %apply-damage-rects-clip (damage-rects)
  "Add valid damage rectangles from DAMAGE-RECTS to the active Cairo path and clip to them.
Returns T if at least one clip rectangle was applied, or NIL otherwise."
  (let ((valid-rects (normalize-damage-rects damage-rects)))
    (when (and valid-rects (active-cairo-context))
      (%apply-normalized-damage-clip valid-rects))))

(defmacro with-damage-clip ((damage-rects) &body body)
  "If DAMAGE-RECTS contains valid rectangles and an active Cairo context exists,
save that context's state, clip to DAMAGE-RECTS, run BODY, and restore state.
Otherwise run BODY directly without clipping."
  (let ((valid-sym (gensym "VALID-RECTS"))
        (ctx-sym (gensym "CTX")))
    `(let ((,valid-sym (normalize-damage-rects ,damage-rects))
           (,ctx-sym (active-cairo-context)))
       (if (and ,valid-sym ,ctx-sym)
           (with-cairo-save-on (,ctx-sym)
             (let ((cairo:*context* ,ctx-sym))
               (%apply-normalized-damage-clip ,valid-sym))
             ,@body)
           (progn ,@body)))))

(defun %normalize-image-path (path)
  (check-type path (or pathname string))
  (let ((resolved (or (probe-file path)
                      (error "Image file does not exist: ~S" path))))
    (uiop:native-namestring resolved)))

(defun load-png-surface (path)
  "Load a PNG image from PATH into a fresh Cairo image surface."
  (let* ((key (%normalize-image-path path))
         (surface (cairo:image-surface-create-from-png key)))
    (unless surface
      (error "Failed to create Cairo surface from PNG: ~S" key))
    surface))

(defun get-png-surface (path)
  "Return a cached Cairo image surface for PATH, loading it on first access.
The returned surface is owned by *IMAGE-SURFACE-CACHE*; do NOT pass it to
CAIRO:DESTROY or WITH-PNG-SURFACE."
  (let ((key (%normalize-image-path path)))
    (or (gethash key *image-surface-cache*)
        (setf (gethash key *image-surface-cache*)
              (load-png-surface key)))))

(defun clear-image-surface-cache ()
  "Destroy all cached Cairo image surfaces and clear *IMAGE-SURFACE-CACHE*."
  (maphash (lambda (_key surface)
             (declare (ignore _key))
             (when surface
               (cairo:destroy surface)))
           *image-surface-cache*)
  (clrhash *image-surface-cache*)
  nil)

(defmacro with-png-surface ((var path) &body body)
  "Bind VAR to a freshly loaded PNG surface for PATH and destroy it on exit."
  `(let ((,var (load-png-surface ,path)))
     (unwind-protect
          (progn ,@body)
       (when ,var
         (cairo:destroy ,var)))))

(defun draw-surface (surface x y &key width height alpha)
  "Draw SURFACE at (X, Y) in the current Cairo context.
Optionally scales to WIDTH and HEIGHT, and applies ALPHA in [0.0, 1.0]."
  (check-type x real)
  (check-type y real)
  (when width (check-type width real))
  (when height (check-type height real))
  (when alpha (check-type alpha real))
  (unless (active-cairo-context)
    (error "No active Cairo context for DRAW-SURFACE"))
  (let* ((src-w (cairo:image-surface-get-width surface))
         (src-h (cairo:image-surface-get-height surface))
         (sx (if (and width (plusp src-w)) (/ width src-w) 1.0))
         (sy (if (and height (plusp src-h)) (/ height src-h) 1.0)))
    (cairo:save)
    (unwind-protect
         (progn
           (cairo:translate x y)
           (unless (and (= sx 1.0) (= sy 1.0))
             (cairo:scale sx sy))
           (cairo:set-source-surface surface 0 0)
           (if alpha
               (cairo:paint-with-alpha alpha)
               (cairo:paint)))
      (cairo:restore))))

(defmacro with-offscreen-surface ((surface-var width height &key (format :argb32)) &body body)
  "Create an offscreen Cairo image surface of WIDTH x HEIGHT, bind CAIRO:*CONTEXT*
to a context on it while exposing SURFACE-VAR, and clean up both on exit."
  (let ((w-sym (gensym "W"))
        (h-sym (gensym "H"))
        (fmt-sym (gensym "FMT"))
        (ctx-sym (gensym "CTX")))
    `(let* ((,w-sym ,width)
            (,h-sym ,height)
            (,fmt-sym ,format)
            (,surface-var (cairo:create-image-surface ,fmt-sym ,w-sym ,h-sym))
            (,ctx-sym (cairo:create-context ,surface-var)))
       (unwind-protect
            (let ((cairo:*context* ,ctx-sym))
              ,@body)
         (when ,ctx-sym
           (cairo:destroy ,ctx-sym))
         (when ,surface-var
           (cairo:destroy ,surface-var))))))

(defun write-surface-png (surface path)
  "Write Cairo SURFACE to PATH as a PNG file and return the resolved pathname."
  (let ((out (if (pathnamep path)
                 path
                 (uiop:parse-native-namestring path))))
    (ensure-directories-exist out)
    (cairo:surface-write-to-png surface (uiop:native-namestring out))
    out))

(defun capture-snapshot (draw-fn &key (width 600) (height 400) png-path)
  "Render DRAW-FN onto an offscreen surface of WIDTH x HEIGHT.
When PNG-PATH is provided, writes a PNG snapshot and returns its pathname;
otherwise returns (VALUES width height)."
  (check-type draw-fn function)
  (with-offscreen-surface (surface width height)
    (funcall draw-fn surface width height)
    (if png-path
        (write-surface-png surface png-path)
        (values width height))))

(defun render-world-snapshot (world render-fn &key width height png-path)
  "Render WORLD via (FUNCALL RENDER-FN WORLD) onto an offscreen surface of
WIDTH x HEIGHT (defaulting to 600x400 if not specified), optionally writing PNG-PATH."
  (check-type render-fn function)
  (let ((w (or width 600))
        (h (or height 400)))
    (capture-snapshot (lambda (_surface _w _h)
                        (declare (ignore _surface _w _h))
                        (funcall render-fn world))
                      :width w
                      :height h
                      :png-path png-path)))
