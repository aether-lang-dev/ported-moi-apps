# Examples

These sources work with 0.85.0 and [1.0.0-rc.1](../docs/sdk-upgrades.md#try-rc1). Use the launcher from the SDK checkout you want to test. No example requires switching the system default to RC1. Six projects pin external packages. Run `moi deps examples/sona --target windows` for Sona or substitute another project and target. See the [package migration table](../docs/sdk-upgrades.md) before copying pins to an older checkout.

For an editable practice project, run `moi new Travel --template checklist --pin`, then `moi test Travel`. Compare its keyboard test with [Tasks](tasks/), which builds the same control with two UI APIs. Look up `moi api search --filter ui/checkbox` to see which properties the control accepts. To include package APIs, restore a project’s dependencies and run `moi api search --project examples/daybreak --filter moi-forms/validate-fields` from the SDK checkout.

The [Native tiles integration example](../tests/fixtures/distributions/README.md) builds a shared app with two Android providers and a desktop fallback. It requires moi 0.60.0 or later.

For [0.55 record syntax](../docs/language.md#immutable-records), start with [Tasks](tasks/tasks/card.moi), then compare the guarded worker result in [Characters](characters/characters/model.moi) with the timer and media handlers in [Sona](sona/sona/app.moi). [Daybreak](daybreak/day/model.moi) combines named construction with positional restoration of saved tasks.

Use a source checkout for these paths. Run from the repository root with `./moi` on Unix or `.\moi.cmd` on Windows. The commands below show a Linux desktop run and a Windows desktop run of the same project.

```sh
./moi test examples/relay
./moi run examples/relay --target linux
```

```powershell
.\moi.cmd test examples/relay
.\moi.cmd run examples/relay --target windows
```

On a Mac use `./moi run examples/relay --target macos`. For a phone, use `moi run examples/relay --serial DEVICE_ID` with the [installed CLI](../README.md#installation). The first build of a project with package pins needs network access or a populated package cache.

## Start small

| Source | Look for |
| --- | --- |
| [Minimal](minimal.moi) and [Signals](signals.moi) | A counter driven by model updates and a second counter with a memoized reader |
| [Mascot](hello.moi) and [themes](themes.moi) | Animation, touch, device feedback and replacing a theme |
| [Form](form.moi) and [editor](editor.moi) | Form submission, first-error focus, pending state, input methods and text selection |
| [Reading log](reading.moi) and [list](list.moi) | Controlled inputs and virtualization of 10,000 rows |
| [Studio](studio.moi) | Responsive panes, a drawer and modal layers |
| [Camera](camera.moi) | Permission requests, preview and capture on a supported device |

Pass a single file to `moi check` or `moi run`. For a distributable build, use a project with `moi.json`.

## Follow a complete project

| Project | Start with | Dependencies |
| --- | --- | --- |
| [Tasks](tasks/) | Compare two spellings of a task card and verify their event and layout parity | SDK libraries |
| [Characters](characters/) | Debounce edits and cancel a worker when its input changes | SDK libraries |
| [Tally](tally/) | Count words, CSV records or folder entries. Export a dated report or open a second window. | `moi-csv`, `moi-datetime`, `moi-pdf` |
| [Relay](relay/) | Start and cancel two producers, then check the final prime count | `moi-channels` on all six targets |
| [Daybreak](daybreak/) | Follow task editing, animated sheets, persistence and sound | `moi-forms`, `moi-sound` and built-in screen tests |
| [Sona](sona/) | Trace one track from indexing to playback and Android controls | `moi-mpv`, `moi-playback`, `moi-metadata`, `moi-settings` and `moi-icons`. Supply your own media. |
| [Palette](palette/) | Follow an accessible swatch down to the native HSV conversion | `moi-swatches` and `moi-spectrum` |
| [Folio](folio/) | Edit an offline note and switch between English and Persian | `moi-i18n` |

All examples support all six release targets. Hardware, permissions and native features can differ by OS. Check the [capability matrix](../docs/capabilities.md) and each project’s manifest. [Headless tests](../docs/testing.md) live under `tests/` in projects that provide them.
