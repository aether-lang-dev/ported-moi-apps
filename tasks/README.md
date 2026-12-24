# Tasks

Three tasks with checkboxes and stars, a count of those done, and a button that reverses their order. Each card is keyed by its task, so a star moves with its task when the order turns round.

Ported to [Aether](https://github.com/aether-lang-dev/aether) from Mohammadreza Hajianpour's [Moi](https://github.com/aether-lang-dev/ported-moi-apps/tree/upstream), where it is [`examples/tasks/main.moi`](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/tasks/main.moi) in Chez Scheme.

![Tasks, the Aether port](screenshot.png)

The port, as it opens.

| | |
|---|---|
| Moi's source | [`examples/tasks/main.moi`](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/tasks/main.moi) |
| Moi's own notes | [`examples/tasks/README.md`](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/tasks/README.md) |
| The port | [`tasks.ae`](tasks.ae), written by [the translator](../tools/aether.ss) and not by hand |
| What the translator is told | [`port.inc`](port.inc): the source, the window's title, and the steps of the check |
| Checked | 4 steps, the same from both: see below |

## The view, as blocks

A view here is nested blocks that read as a description of the screen and are code that runs: the style aether-ui calls a [DSL with Scope](https://github.com/aether-lang-dev/aether-ui/blob/main/docs/guide/dsl-with-scope.md) ([more in the ports' README](../README.md#views-as-blocks)). This is one task's card, in [Moi](https://github.com/aether-lang-dev/ported-moi-apps/blob/upstream/examples/tasks/tasks/card.moi) and in [`tasks.ae`](tasks.ae):

```scheme
(defview task-card [task]
  (ui/card
    (ui/row
      (ui/checkbox
        (name (string-append "Complete " task.title))
        (checked task.completed?)
        (on-change (toggle-task task.id)))
      (ui/text task.title (font-size 16) (font-weight :medium))
      (ui/spacer)
      (ui/icon-button :star
        (name (string-append "Favorite " task.title))
        (selected task.favorite?)
        (on-click (favorite-task task.id))))
    (padding 16)
    (corner-radius 20)
    (animate :spring)))
```

```aether
task_card(task: Task) {
    transition("bounce") {
        corner_radius(20.0) {
            surface("view/task-card", "solid", 16.0) {
                row("row", space("sm"), "center") {
                    checkmark("checkbox#0", "Complete ${task.title}", task.completed, toggle_task(task.id))
                    typography(16.0, "medium", "") {
                        label("text#0", task.title)
                    }
                    spacer("spacer#0")
                    selected(task.favorite) {
                        icon_button("icon-button#0", "star", "Favorite ${task.title}", favorite_task(task.id))
                    }
                }
            }
        }
    }
}
```

Moi's properties, which trail the element they belong to (`(corner-radius 20)`, `(animate :spring)`, `(selected ...)`), become blocks around it: `corner_radius(20.0) { ... }` holds for what its block makes, and so do `transition`, `typography` and `selected`. The view calls `task_card(task)` inside a `for` over the tasks, each in a `keyed` block, which is how a card keeps its place when the order turns round.

## Running it

From the root of this repository:

```sh
./port.sh tasks
```

```sh
tasks/build/tasks
```

The first translates Moi's source, builds it and checks it; the second opens the window. To build it without the check, which is the slow part, `./port.sh --skipTests tasks`: the port is then built and not held to Moi's. What `port.sh` needs is in [the ports' README](../README.md#running-it).

Check **Sketch** and the count changes. Star **Read**, then press **Reverse order**.

## How it is checked

`port.sh` runs Moi's own app, with no window, and the port through the same 4 steps, and compares what each has on screen after every one: each element's place, size, state and name. They must be the same to the letter. The steps are the `taps` of [`port.inc`](port.inc). What this does not cover is in [the ports' README](../CHECK.md).

## The picture

```sh
./shot.sh tasks
```

[`shot.sh`](../shot.sh) runs the port with no window and asks aether-ui's test driver for a screenshot.
