(defpackage #:morphenator-core
  (:use #:cl)
  (:nicknames #:mc)
  (:import-from #:defclass-std #:defclass/std)
  (:export
   ;; Cairo context & surfaces
   #:active-cairo-context
   #:*image-surface-cache*
   #:load-png-surface
   #:get-png-surface
   #:clear-image-surface-cache
   #:with-png-surface
   #:draw-surface

   ;; Colors
   #:*named-colors*
   #:clear-rgba-cache
   #:rgba-for-color
   #:set-rgba

   ;; Damage rect helpers
   #:normalize-damage-rect
   #:normalize-damage-rects
   #:expand-damage-rect
   #:clamp-damage-rect
   #:bounding-damage-rect
   #:with-clip-rect
   #:with-damage-clip

   ;; Display host & backend protocol
   #:*default-host*
   #:display-host
   #:headless-host
   #:width
   #:height
   #:host-width
   #:host-height
   #:host-dimensions
   #:set-host-dimensions
   #:host-damage-rects
   #:active-damage-rects
   #:frame-damage-rects
   #:frame-full-redraw-p
   #:latch-frame-damage
   #:consume-frame-damage
   #:note-damage
   #:note-full-damage
   #:has-pending-damage-p
   #:pending-damage
   #:clear-damage
   #:flush-damage
   #:request-redraw
   #:focus-host
   #:host-draw-fn
   #:host-event-fn

   ;; Offscreen rendering & snapshots
   #:with-offscreen-surface
   #:write-surface-png
   #:capture-snapshot
   #:render-world-snapshot))
