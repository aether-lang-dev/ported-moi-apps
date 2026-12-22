# Upgrade moi

## Moving to 2.0

**2.0.0 is the stable SDK.** Projects on beta.1 or RC1 can keep their [24 package versions](#package-migration-table). For a 1.x application, keep the 1.1 SDK and its package pins together until you can migrate the whole project.

For an SDK source checkout that still has CMake output from the retired top-level native directory, review `moi clean --dry-run` and clean the affected desktop target with `moi clean --target windows` (substitute `linux` or `macos` as appropriate) before rebuilding. See [cleanup scope](projects.md#clean-build-outputs). Fresh installs need no cleanup.

1. Save your sources, package pins and Android locks. If Charts or Markdown shares a graph with other packages, remove those preview pins using `moi remove NAME` with the old SDK first. Batch updates skip previews and reject mixed SDK ranges. Pin any projects staying on 1.1.0 before running the [installer](../README.md#installation). Clear any prerelease override in `MOI_VERSION`.
2. If you have a global `MOI_REGISTRY` override, unset it for this project or [select the SDK 2 catalog](libraries.md#sdk-ranges). Run `upgrade --dry-run --project . --target windows` with the installed 2.0 executable, for example `& "$HOME/.moi/sdk/moi/2.0.0/moi.cmd" upgrade --dry-run --project . --target windows` in PowerShell. On Unix use the corresponding `moi` launcher and target. Review the indirect pins for Playback and Spectrum.
3. Put `2.0.0` in [`.moi-version`](projects.md#pin-a-project-to-an-sdk), confirm with `moi docs` and apply the source changes below. Use `moi update` for shared packages and `moi update --flavor NAME --target arm64-v8a` for each Android flavor. Restore removed previews with `moi add moi-charts@0.1.0-preview.5` or `moi add moi-markdown@0.1.0-preview.6`, preserving flavor and `--dev` flags. For a single existing preview pin use `moi update NAME@VERSION`.
4. Review the pins, run `moi deps .`, restart the editor server, then run `moi check .` and `moi test .`. Repeat restore with `--offline` for each target. Review Android lock changes before shipping. To roll back, restore the saved files and prior SDK pin together.

| Old spelling or behavior | Migration |
| --- | --- |
| `define-model`, `moi/model` | Use `(defstruct Counter {.count 0})` and `(Counter-new {})`. In [Chez](syntax.md#reducers-in-chez-scheme) import `defstruct` and use bracketed defaults. Replace higher-order constructor references with a thunk such as `(lambda () (counter-new))`. Rename any field called `new`. |
| `event-case` | Use `defevent` for a reducer or `match` for an expression. Keep a final fallback. |
| `moi/container` | Use `moi/view` for hosting and `moi/ui` for declarative controls. |
| `moi/container/tree` or `moi/ui/tree` | Use `moi/view/tree`. |
| `moi/playback` | Declare playback and metadata dependencies separately and choose a provider. See [Sona’s manifest](../examples/sona/moi.json) for the mpv provider. |
| `run-app` | Use `moi/run` or `view/run`. Handle taps in the reducer. Return a changed model on each timer event that should repaint. A draw return value no longer schedules a frame. |
| Headerless Scheme program | Write an explicit `(import (chezscheme) (moi) ...)`. The raw Scheme and live-reload paths remain available. |
| Historical converters and scripts | Run source conversions with [1.1.0](https://github.com/moi-meta/moi/blob/v1.1.0/docs/language.md#migrate-a-scheme-app) first. Use `moi.cmd` or `./moi`, with options such as `--target` and `--host-only`. |
| Package authoring | Use [registry schema 2](libraries.md#sdk-ranges) and [editor schema 2](extensions.md). A prerelease minimum admits that exact candidate. Name other tested candidates explicitly. Native plugin ABI 2 and service revisions are unchanged. |

## Upgrading to stable 1.1.0

The following instructions apply to projects staying on the 1.x line. Set `MOI_VERSION` to `1.1.0` for the installer and pin the project.

The application language and native plugin ABI are unchanged. The new [public reference](https://moi-meta.github.io/moi/v1.1.0/) includes every registered release. Package pins for moi 1.0.x end before 1.1.0. Update shared dependencies first, then each flavor. Use the [1.0.1 instructions](https://github.com/moi-meta/moi/blob/v1.0.1/docs/sdk-upgrades.md) for Back navigation and the [0.85 migration](#move-a-working-checkout) for older applications.

## Upgrade a project

1. Save a working revision including `.moi-version`, `moi.json` and `moi-lock/`. Keep the old SDK installed. When upgrading an installed app, back up representative data and keep the signing key.
If your app uses Charts or Markdown previews, remove those pins with the previous SDK before switching. Re-add the exact new preview versions after updating the stable dependencies. For local archives or direct URLs, replace the pin using the corresponding author release.

2. Run the [stable installer](../README.md#installation) with `MOI_VERSION` unset. A stable install updates the default launcher for **unpinned projects**. Pin any project that needs to keep its old SDK before you install. For an exact install after a newer version ships, set `MOI_VERSION` to `1.1.0` just for the installer.
3. Preview the change from the installed 1.1.0 SDK, even when the project still selects an older one. Substitute your `MOI_SDK` root if customized.

**Windows PowerShell**

```powershell
& "$HOME/.moi/sdk/moi/1.1.0/moi.cmd" upgrade --dry-run --project . --target windows
```

**Linux x64 and macOS preview**

```sh
"$HOME/.moi/sdk/moi/1.1.0/moi" upgrade --dry-run --project . --target linux
```

Use `--target macos` on a Mac. Preview shared dependencies before updating store flavors. Review the [package migration table](#package-migration-table). The dry run leaves project files untouched.

4. Put the single line `1.1.0` in [`.moi-version`](projects.md#pin-a-project-to-an-sdk) next to `moi.json`. Run `moi docs` at the project root and check the version. Restart the [editor language server](editors.md#use-the-project-sdk).
5. Run `moi update` from the app root. For each Android flavor, preview with `moi upgrade --dry-run --project . --flavor NAME --target arm64-v8a`, then run `moi update --flavor NAME --target arm64-v8a`. Restore any preview dependencies using the exact versions in the SDK 1.1 column. Check the diff and verify each shipping target. For example, on Windows run

```sh
moi deps . --target windows
moi check . --target windows
moi test .
moi deps . --target windows --offline
moi build . --target windows --release
```

Test the new build over a previous installation with real data. The [production suite](testing.md#production-validation) shows how to verify Windows archive replacement and signed Android updates.

To roll back development, restore the original sources, package pins and locks together. Explicitly pin the previous SDK if the project used to rely on the default. Restart the language server, confirm `moi docs` and rerun the previous tests. Changing the SDK pin cannot downgrade an installed app or undo a database migration.

## Try RC2

To reproduce the second candidate, use the [archived RC2 instructions](https://github.com/moi-meta/moi/blob/v1.0.0-rc.2/docs/sdk-upgrades.md#try-rc2). An explicit prerelease install preserves an existing launcher.

## Try RC1

To reproduce the first candidate, use the [archived RC1 instructions](https://github.com/moi-meta/moi/blob/v1.0.0-rc.1/docs/sdk-upgrades.md#try-rc1). Restore the matching project pin and restart the language server.

## Move a working checkout

1. Save your sources, `.moi-version`, `moi.json`, any local packages and `moi-lock/` in version control. Run your tests on the original SDK. Keep it installed. Use a separate working branch for the upgrade.
2. Use the [installer](../README.md#installation) with `MOI_VERSION=0.85.0` for this intermediate step. From the new SDK, run `moi upgrade --dry-run --project PATH --target windows` and repeat for each target. For Android add `--flavor NAME` for each store. Check both `arm64-v8a` and `x86_64`. A preview can fill the download cache. It leaves the project untouched.
3. Apply the source changes below. Set the project pin to `0.85.0`. Run the following in the project directory. Substitute your target and repeat `moi update --flavor NAME --target arm64-v8a` for each applicable flavor after updating the shared pins.

```sh
moi update --target windows
moi deps . --target windows
moi check . --target windows
moi test .
moi deps . --target windows --offline
```

4. Review the [dependency diff](libraries.md#upgrade-a-pinned-project). Bulk update selects compatible stable packages. Upgrade previews explicitly, for example `moi update moi-charts@0.1.0-preview.3`. Revisit direct URL and local pins separately. Preserve test-only dependencies and check both shared and release-only flavor settings. Never widen the SDK bounds inside a published package.
5. Check optimized builds on every shipping target. For Android, review changes to Maven artifacts and checksums before committing regenerated locks. [Normal builds require the reviewed locks](libraries.md). Close development hosts and restart both the app and language server after a native dependency change.
6. If any step fails, restore the original sources, pins and locks together. Switch to the old SDK and run `moi deps . --offline` followed by the original tests. A missing cached archive needs a connected restore of that exact version.

## Earlier SDKs

- **0.83 and 0.84** already use the current application grammar. The library classifications add guidance. Existing projects can keep compatible 0.x packages on 0.85.0. Select new package versions before switching to 1.0.0.
- **0.73 through 0.82** use the [1.1.0 source converter](https://github.com/moi-meta/moi/blob/v1.1.0/docs/language.md#upgrading-from-082) on a separate copy before installing 2.0.
- **0.61 through 0.72** also require the [ABI 2 upgrade](libraries.md#upgrading-native-plugins). Use explicit package updates for versions absent from the bundled catalog. Keep existing application versions and signing identities separate from SDK changes.
- For older projects, work through the intervening [release notes](../CHANGELOG.md). Use the matching migration command for each earlier grammar. Replace retired package names and the old testing packages before importing `(open moi/test)` and `moi/test/screen`. Automated direct migration from every historical release is outside the tested path.

## Package migration table

The [catalog](../registry/registry-v2.json) keeps all 105 earlier pins. All 24 current pins admit beta.1, RC1 and stable 2.x. When upgrading from beta.1 or RC1, change the SDK pin and run `moi deps . --offline` to check the cached archives. The package pins stay the same. Other prereleases need a separate opt-in. Preview packages require an exact version.

| Package | SDK 1.1 | SDK 2.0 RC1 | Targets | Exact requirement |
| --- | --- | --- | --- | --- |
| [moi-adivery](https://moi-meta.github.io/moi/v2.0.0/#moi-adivery@0.5.0) | 0.4.0 | 0.5.0 | Android | — |
| [moi-channels](https://moi-meta.github.io/moi/v2.0.0/#moi-channels@0.4.0) | 0.3.0 | 0.4.0 | All six | — |
| [moi-charts](https://moi-meta.github.io/moi/v2.0.0/#moi-charts@0.1.0-preview.5) | 0.1.0-preview.4 | 0.1.0-preview.5 | Windows and Android | — |
| [moi-crypto](https://moi-meta.github.io/moi/v2.0.0/#moi-crypto@0.4.0) | 0.3.0 | 0.4.0 | All six | — |
| [moi-csv](https://moi-meta.github.io/moi/v2.0.0/#moi-csv@0.4.0) | 0.3.0 | 0.4.0 | All six | — |
| [moi-datetime](https://moi-meta.github.io/moi/v2.0.0/#moi-datetime@0.4.0) | 0.3.0 | 0.4.0 | All six | — |
| [moi-forms](https://moi-meta.github.io/moi/v2.0.0/#moi-forms@0.6.0) | 0.5.0 | 0.6.0 | All six | — |
| [moi-google-ads](https://moi-meta.github.io/moi/v2.0.0/#moi-google-ads@0.4.0) | 0.3.0 | 0.4.0 | Android | — |
| [moi-google-billing](https://moi-meta.github.io/moi/v2.0.0/#moi-google-billing@0.4.0) | 0.3.0 | 0.4.0 | Android | — |
| [moi-i18n](https://moi-meta.github.io/moi/v2.0.0/#moi-i18n@0.6.0) | 0.5.0 | 0.6.0 | All six | — |
| [moi-icons](https://moi-meta.github.io/moi/v2.0.0/#moi-icons@0.5.0) | 0.4.0 | 0.5.0 | All six | — |
| [moi-markdown](https://moi-meta.github.io/moi/v2.0.0/#moi-markdown@0.1.0-preview.6) | 0.1.0-preview.5 | 0.1.0-preview.6 | Windows and Android | — |
| [moi-metadata](https://moi-meta.github.io/moi/v2.0.0/#moi-metadata@0.5.0) | 0.4.0 | 0.5.0 | All six | — |
| [moi-mpv](https://moi-meta.github.io/moi/v2.0.0/#moi-mpv@6.0.0) | 5.0.0 | 6.0.0 | All six | moi-playback@0.6.0 |
| [moi-myket-billing](https://moi-meta.github.io/moi/v2.0.0/#moi-myket-billing@0.4.0) | 0.3.0 | 0.4.0 | Android | — |
| [moi-pdf](https://moi-meta.github.io/moi/v2.0.0/#moi-pdf@0.4.0) | 0.3.0 | 0.4.0 | All six | — |
| [moi-playback](https://moi-meta.github.io/moi/v2.0.0/#moi-playback@0.6.0) | 0.5.0 | 0.6.0 | All six | — |
| [moi-secure-storage](https://moi-meta.github.io/moi/v2.0.0/#moi-secure-storage@0.4.0) | 0.3.0 | 0.4.0 | All six | — |
| [moi-settings](https://moi-meta.github.io/moi/v2.0.0/#moi-settings@0.4.0) | 0.3.0 | 0.4.0 | All six | — |
| [moi-sound](https://moi-meta.github.io/moi/v2.0.0/#moi-sound@0.4.0) | 0.3.0 | 0.4.0 | All six | — |
| [moi-spectrum](https://moi-meta.github.io/moi/v2.0.0/#moi-spectrum@5.0.0) | 4.0.0 | 5.0.0 | All six | — |
| [moi-swatches](https://moi-meta.github.io/moi/v2.0.0/#moi-swatches@7.0.0) | 6.0.0 | 7.0.0 | All six | moi-spectrum@5.0.0 |
| [moi-tapsell](https://moi-meta.github.io/moi/v2.0.0/#moi-tapsell@0.4.0) | 0.3.0 | 0.4.0 | Android | — |
| [moi-cafebazaar-billing](https://moi-meta.github.io/moi/v2.0.0/#moi-cafebazaar-billing@0.3.0) | 0.2.0 | 0.3.0 | Android | — |

All six means Windows x64, Linux x64, macOS ARM64 and x64, and Android ARM64 and x86-64. Both Android ABIs are included wherever Android appears. Package releases retain their own [licenses and support policies](libraries.md). macOS remains in preview.

## Validation

Run `moi test --suite upgrade` for resolver conflicts and launcher rollback. Run `moi test --suite package-upgrade` for the [real package and offline restore checks](testing.md#package-migration). Use the 1.1.0 SDK to reproduce its historical migration matrix.

On 1.0.0, the combined 16-package release ran on Windows x64 and a physical Galaxy A34. See the [release evidence](testing.md#stable-release-coverage) for upgrade, input and rendering coverage.

In RC1 the [release probe](../tests/integration/compat-release.ss) combined all 16 six-target packages. It ran on Windows x64, Linux x64, both Mac architectures and the Android x86-64 emulator. Android ARM64 was build-only. The [preview fixture](../tests/integration/ecosystem.ss) ran on Windows and built for both Android ABIs. The [store fixture](../tests/integration/store-packages.ss) exercised Play Billing with AdMob and Myket Billing with either Adivery or Tapsell. Each pair built with a fresh lock and rebuilt offline. Launch, pause and resume ran on the emulator. These tests avoid live purchases and ad delivery. See [testing](testing.md) for reproduction.

RC2 repeated the published package and rollback checks and ran the combined 16-package release on Windows x64 and a physical Galaxy A34. See the [RC1 validation matrix](../PLAN.md#100-rc1--feature-freeze) for the other hosts and the [RC2 results](testing.md#production-validation) for device, renderer and test limits.
