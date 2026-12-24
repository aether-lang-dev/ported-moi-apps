# Camera

Moi's camera sample: **Open camera** starts a preview, drawn as large as fits in the middle of the page, **Save photo** writes the picture to `snapshot.png` in the app's own directory and closes the camera, and the heading says what has become of it: waiting, refused, gone, saved.

**The port has no camera.** aether-ui has no word for one, and nothing here opens one, looks for one or has the system ask whether one may be used. In a window **Open camera** says **Camera unavailable**, which is what Moi's own app says on a machine that has none. The rest of the app is translated and is checked against Moi's with a stand-in camera on both sides.

Ported to [Aether](https://github.com/aether-lang-dev/aether) from Mohammadreza Hajianpour's [Moi](https://github.com/aether-lang-dev/ported-moi-apps/tree/upstream), where it is [`examples/camera.moi`](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/camera.moi) in Chez Scheme.

![Camera, the Aether port](screenshot.png)

The port, after **Open camera**.

| | |
|---|---|
| Moi's source | [`examples/camera.moi`](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/camera.moi) |
| Moi's own notes | [`docs/services.md`](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/docs/services.md#camera), on the camera |
| The port | [`camera.ae`](camera.ae), written by [the translator](../tools/aether.ss) and not by hand |
| What the translator is told | [`port.inc`](port.inc): the source, the window's title, where it keeps its photo, and the steps of the check |
| The camera | none. Moi's `moi/camera` is [`moi_ui.ae`](../moi_ui.ae)'s `camera_*` words, which say there is no camera, and under the check are a stand-in |
| Checked | 50 steps, the same from both, with a stand-in camera: see below |

## The view, as blocks

A view here is nested blocks that read as a description of the screen and are code that runs: the style aether-ui calls a [DSL with Scope](https://github.com/aether-lang-dev/aether-ui/blob/main/docs/guide/dsl-with-scope.md) ([more in the ports' README](../README.md#views-as-blocks)). This is the preview and the two buttons under it, in [Moi](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/camera.moi) and in [`camera.ae`](camera.ae):

```scheme
(defn preview [tree node]
  (when (positive? (camera/width))
    (let* [box (view/node-bounds node)
        scale (min (/ (layout/width box) (camera/width)) (/ (layout/height box) (camera/height)))
        w (* scale (camera/width)) h (* scale (camera/height))]
      (camera/preview
        (layout/bounds (+ (layout/x box) (/ (- (layout/width box) w) 2))
          (+ (layout/y box) (/ (- (layout/height box) h) 2)) w h)))))
```

```scheme
(view/size #f (layout/flex 1) (view/canvas 'frame preview))
(if (eq? mode 'preview)
  (view/selected #t (view/button 'save "Save photo" '(save)))
  (view/disabled (eq? mode 'pending) (view/button 'open "Open camera" '(open))))
(view/disabled (not (memq mode '(pending preview))) (view/button 'close "Close" '(close)))
```

```aether
size(fill(), flex(1.0, 0.0, -1.0)) {
    painted() callback |node: int| {
        if camera_width() > 0 {
            box = node_bounds(node)
            scale = fmin(box.width / ((camera_width()) as float), box.height / ((camera_height()) as float))
            w = scale * ((camera_width()) as float)
            h = scale * ((camera_height()) as float)
            camera_preview(bounds(box.x + (box.width - w) / 2.0, box.y + (box.height - h) / 2.0, w, h))
        }
    }
    canvas("frame")
}
if mode == "preview" {
    selected(true) {
        button("save", "Save photo", msg("save"))
    }
} else {
    disabled(mode == "pending") {
        button("open", "Open camera", msg("open"))
    }
}
disabled(!(mode == "pending" || mode == "preview")) {
    button("close", "Close", msg("close"))
}
```

`canvas` is an element with nothing of its own to show and nothing in it: all it is, is the room `size` gives it, here whatever the heading and the buttons leave (`flex`), and the closure `painted()` hands it. That closure is not run when the view is built. It is kept, and run each time the element is drawn, and what it asks then, how large the camera's picture is, is nowhere in the app's model: the view is the same from one frame to the next, and the painter is what changes. Moi's `preview` is a function named where the canvas is made; the translator writes it out there, since a closure is what `painted()` takes.

## Running it

From the root of this repository:

```sh
./port.sh camera
```

```sh
camera/build/camera
```

The first translates Moi's source, builds it and checks it; the second opens the window. To build it without the check, which is the slow part, `./port.sh --skipTests camera`: the port is then built and not held to Moi's. What `port.sh` needs is in [the ports' README](../README.md#running-it). It makes the directory the photo would go in as it starts, `Camera/data` in the user's preferences directory, as Moi's does; nothing is ever written in it, there being no camera.

**Open camera** says there is none.

## How it is checked

No camera is opened in the check either, on either side, and none is looked for. Moi's copy of the app is given [`tools/aether/camera.sls`](../tools/aether/camera.sls) in place of his `moi/camera`, so his native camera code is not built into what runs, and the port's runtime has the same stand-in to the letter. With nothing said there is no camera. `MOI_CAMERA=front,back` in a run's `env` is the cameras there are taken to be; opening one gives `pending`, or what `MOI_CAMERA_ANSWER` says; and the steps `&camera=ready`, `&camera=denied`, `&camera=disconnected` and `&camera=frame` are what becomes of it after that: the user's answer, the camera unplugged, a picture come from it. The picture is 48 by 64 and one green, as the one in Moi's own camera test is.

`port.sh` runs Moi's own app, with no window, and the port through the same 50 steps, and compares what each has on screen after every one: each element's place, size, state and name; what the preview's painter is asked to draw and where; and what each asked of the camera, line for line. They must be the same to the letter. So must the files each writes, byte for byte: each side is given a home of its own, and `snapshot.png` is there on both after **Save photo**. The steps are the `taps` of [`port.inc`](port.inc), and four runs more:

- no camera: Open camera, which says so; Close, which is off; the app put aside and ended; Tab and Enter;
- [`fixtures-two/`](fixtures-two/), two cameras, of which the app takes the one at the back: waiting; the answer; no picture yet; pictures, and the preview painted; the photo saved; closed; refused; the camera gone; put aside and ended while it waits;
- [`fixtures-front/`](fixtures-front/), one that answers at once; [`fixtures-denied/`](fixtures-denied/), one that is refused as it is opened;
- [`fixtures-blocked/`](fixtures-blocked/), a directory where the photo would go: **Could not save photo**.

What this does not cover is in [the ports' README](../CHECK.md). Not covered here, and it is most of what a camera is:

- A camera. Finding the devices, the system's question, frames arriving, a picture turned upright, and the preview's pixels are Moi's native code (SDL's and Android's cameras), which the check leaves out on purpose and the port does not have.
- The PNG. `snapshot.png` is the stand-in's own bytes on both sides, so the check holds where the file goes, its name, and that it is whole or not there; not that a frame is encoded rightly.
- `busy`, a second camera opened while one is open: the app never asks.

## The picture

```sh
CFFIXED_USER_HOME=$(mktemp -d) ./shot.sh camera 180,534
```

[`shot.sh`](../shot.sh) runs the port with no window and asks aether-ui's test driver for a screenshot. The home is one made for the picture, so that the directory the app makes as it starts is not the user's.
