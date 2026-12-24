;what tools/aether.ss needs to know of examples/camera.moi that its Scheme
;leaves to its values.
(source "examples/camera.moi")
(module "camera")
(title "camera")
(types)
;it keeps its photo in the user's preferences directory, by the name Camera
;whatever it is told: the check gives each side a home of its own
(store "CAMERA_STORE")
(kept "Camera")
;No camera is opened in the check, and none is looked for: both sides have
;a stand-in (tools/aether/camera.sls, and moi_ui.ae's). With nothing said
;there is no camera, as on moi's host where there is none: Open camera says
;so; Close, which is off, takes nothing; the app put aside and ended; Tab to
;Open camera and Enter; and the timer, which is not set
(taps "open" "close" "&pause" "open" "&stop" "x^tab" "x^enter" "!preview" "x^escape")
;two cameras, of which it takes the one at the back: waiting for an answer,
;Open off meanwhile; the answer, and no picture yet; a picture, and the
;preview painted; another; the photo saved, which closes the camera; opened
;again and closed; opened and refused; a preview, and the camera gone; and
;put aside, and ended, while it waits
(from "fixtures-two" "open" "!preview" "open" "&camera=ready" "!preview" "&camera=frame" "!preview" "&camera=frame" "!preview" "!preview" "save" "!preview" "open" "&camera=ready" "&camera=frame" "!preview" "close" "open" "&camera=denied" "!preview" "open" "&camera=ready" "&camera=frame" "!preview" "&camera=disconnected" "!preview" "open" "&pause" "open" "&stop")
;one camera at the front, which answers at once; and the photo saved
(from "fixtures-front" "open" "&camera=frame" "!preview" "save")
;one that is refused as it is opened
(from "fixtures-denied" "open" "open")
;a directory where the photo would go: it says it could not save
(from "fixtures-blocked" "open" "&camera=frame" "!preview" "save" "open")
