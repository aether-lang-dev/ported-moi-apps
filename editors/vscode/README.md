# moi for VS Code

**2.0 alpha** · Both editors use the selected SDK’s language server. In a project pinned to `2.0.0-alpha.1`, try `(import moi:app)` followed by `(app/define-model Counter)`. The diagnostic recommends `defstruct`. Replace the declaration with `(defstruct Counter {.count 0})`. Completion and hover should offer `Counter-new` and `Counter-update`. Keep applications with 1.1 package pins on 1.1.0 until the beta migration.

Explore the [API reference](https://moi-meta.github.io/moi/) before installing packages. Hover over a binding to inspect its arguments, defaults, result, failure modes and examples where documented. The **API reference** link opens the matching release for a registered dependency. Run `moi deps .` after changing pins and restart the language server.

Hover over an SDK import such as `moi/ui` to check whether the library is stable or experimental. Hover over `ui/text` for its signature, example and declaring interface. Retired imports and declarations produce diagnostics pointing to replacements. Package and local declarations keep their own help. See the [stability guide](https://github.com/moi-meta/moi/blob/v2.0.0-alpha.1/docs/api-stability.md).

Open the project root as a single workspace folder. With the installed moi launcher, the server follows the exact SDK in [`.moi-version`](https://github.com/moi-meta/moi/blob/v2.0.0-alpha.1/docs/projects.md#pin-a-project-to-an-sdk). Set the pin to `2.0.0-alpha.1` for an alpha test project or `1.1.0` for a project that uses the stable package catalog. Run `moi docs` in that directory to confirm which SDK is active. Reload the window after changing the pin.

With SDK 1.1.0, run `moi deps .` to restore [package-defined forms](https://github.com/moi-meta/moi/blob/v2.0.0-alpha.1/docs/extensions.md). Hover over `forms/validate-fields` for an example, complete `receive` inside `channels/select` or jump from a received value to its binding. Format Document and diagnostics use the pinned rules without running package macros.

For [CSV, dates and PDF](https://github.com/moi-meta/moi/blob/v2.0.0-alpha.1/docs/reports.md), open Tally after `moi deps .`. Hover over `csv/write-safe-row!`, inspect the cancellation argument of `pdf/write-report` or navigate to `dt/format-date` in the pinned source.

Use **Rename Symbol** on a local parameter or private definition. In a file with `(import)`, place the cursor on `ui/text` and choose **Import moi/ui** in Code Actions. A missing registry package gets a suggested command for review. The editor never installs it. Run `moi api search --filter ui/text` to see the same documentation offline.

Open **Code Actions** in a `defview` or `defmemo` and choose **Inspect live animations**. [Select a track in the REPL](https://github.com/moi-meta/moi/blob/v2.0.0-alpha.1/docs/motion.md#tune-a-running-animation), then use Code Actions to pause, step, resume, replay or reset it.

Run `moi dev` and open **Code Actions** in a `defevent`. Choose **Record model history** for 60 snapshots of all fields. Step back to see the earlier view, then resume from the latest state or branch from the selected ID. For private data, [start with field exclusions](https://github.com/moi-meta/moi/blob/v2.0.0-alpha.1/docs/development.md#what-gets-recorded) in the terminal.

Hover over `screen/mount-at`, `screen/render-at!`, `screen/focused?`, `screen/role` or `screen/accessible-name` in a test importing `moi/test/screen`. Each entry describes its arguments, result and a usage example.

Install the [moi SDK](https://github.com/moi-meta/moi#installation) and download [moi-language-0.50.0.vsix](https://github.com/moi-meta/moi/releases/download/v2.0.0-alpha.1/moi-language-0.50.0.vsix) from SDK 2.0.0-alpha.1. Choose **Extensions → Install from VSIX…** or run `code --install-extension moi-language-0.50.0.vsix`. Open a trusted project with a `.moi` file.

Import `moi/async` and hover over `async/flush` to see how to wait for a pending write during shutdown. The same language server recognizes moi-mpv 3.1.1.

Run `moi dev` with the same SDK as the editor. Change a function without saving, then open **Code Actions** inside its definition. Choose **moi: Try … in running app** for your target or **moi: Undo last live edit** to restore the previous behavior. [Try a reducer in the starter app](https://github.com/moi-meta/moi/blob/v2.0.0-alpha.1/docs/development.md#try-one-function).

Hover over `ui/column` or `ui/spacer` for automatic keys. Hover over `key` inside `ui/each` to see when item IDs are required. See [UI identity](https://github.com/moi-meta/moi/blob/v2.0.0-alpha.1/docs/views.md#keep-identity-stable).

Hover over `async/flush` to check write ordering, `async/watch` for queue pressure and `view/field` for rejected edits. Sona’s exported helpers include hover documentation.

Write named tests with (open moi/test) and import moi/test/screen for headless views. Hover over expect for both forms, or jump from a row argument to its declaration in test-each. See the [testing guide](https://github.com/moi-meta/moi/blob/v2.0.0-alpha.1/docs/testing.md#testing-an-app).

Use `on`, `when` and `=>` in event handlers. Hover over each marker for help, then use Go to Definition on a payload name in a guard or result. See the [event and matching guide](https://github.com/moi-meta/moi/blob/v2.0.0-alpha.1/docs/language.md#match-a-value).

Run `moi deps` in the project folder before navigating into a package. Hover over a procedure for its arguments and examples. Ctrl+click a module path in `import` to open its library.

The extension starts `moi lsp`. Use **Go to Definition**, **Find All References**, **Format Document** and **moi: Show Macro Expansion**. Type `.` after a model value or `/` after an import prefix for completion.

To target a checkout, set the user setting `moi.server.path` to an absolute path to `moi.cmd` on Windows or `moi` on Linux and macOS and provide `MOI_SDK` in the editor environment. Reload the window after changing the setting. The extension runs in trusted workspaces.

[Editor guide](https://github.com/moi-meta/moi/blob/main/docs/editors.md) · [MIT license](https://github.com/moi-meta/moi/blob/main/LICENSE)
