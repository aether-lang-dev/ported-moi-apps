# Upgrade to moi 1.0.1

From 1.0.0, update your SDK pin and rebuild each Android variant to receive the [Back navigation fix](navigation.md#android-back). Keep existing package versions and Android locks. Projects with a private Back adapter should remove it from every flavor before rebuilding. The published package catalog, [public API, language and plugin ABI](api-stability.md) are unchanged.

Projects on RC1 or RC2 can keep their package versions and Android locks. On 0.85.0, check that each pin allows 1.0.1. Upgrade older pins on 0.85.0 before switching SDKs. For earlier projects, [move to 0.85.0 first](#move-a-working-checkout).

## Upgrade a project

1. Save a working revision including `.moi-version`, `moi.json` and `moi-lock/`. Keep the old SDK installed. When upgrading an installed app, back up representative data and keep the signing key.
2. Run the [stable installer](../README.md#installation) with `MOI_VERSION` unset. A stable install updates the default launcher for **unpinned projects**. Pin any project that needs to keep its old SDK before you install. For an exact install after a newer version ships, set `MOI_VERSION` to `1.0.1` just for the installer.
3. Preview the change from the installed 1.0.1 SDK, even when the project still selects an older one. Substitute your `MOI_SDK` root if customized.

**Windows PowerShell**

```powershell
& "$HOME/.moi/sdk/moi/1.0.1/moi.cmd" upgrade --dry-run --project . --target windows
```

**Linux x64 and macOS preview**

```sh
"$HOME/.moi/sdk/moi/1.0.1/moi" upgrade --dry-run --project . --target linux
```

Use `--target macos` on a Mac. Repeat for each Android ABI and flavor. Review the [package migration table](#package-migration-table). The dry run leaves project files untouched.

4. Put the single line `1.0.1` in [`.moi-version`](projects.md#pin-a-project-to-an-sdk) next to `moi.json`. Run `moi docs` at the project root and check the version. Restart the [editor language server](editors.md#use-the-project-sdk).
5. Restore the dependencies and verify each shipping target. For example, on Windows run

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
- **0.73 through 0.82** use the [language migration](language.md). On a clean copy run `moi migrate MyApp --from-082 --output MyApp83`. Review cases involving lists, destructuring, custom macros and evaluation order. Run the formatter and tests before replacing your sources.
- **0.61 through 0.72** also require the [ABI 2 upgrade](libraries.md#upgrading-native-plugins). Use explicit package updates for versions absent from the bundled catalog. Keep existing application versions and signing identities separate from SDK changes.
- For older projects, work through the intervening [release notes](../CHANGELOG.md). Use the matching migration command for each earlier grammar. Replace retired package names and the old testing packages before importing `(open moi/test)` and `moi/test/screen`. Automated direct migration from every historical release is outside the tested path.

## Package migration table

The [v2 catalog](../registry/registry-v2.json) retains all 57 earlier entries and adds these 23 releases. [Schema 1](../registry/registry-v1.json) remains frozen for older clients. Each new range starts at 0.85.0, ends before 1.1.0 and explicitly permits 1.0.0-rc.1 and 1.0.0-rc.2. These bounds describe resolver eligibility. See the [validation results](#validation) for runtime coverage. A candidate SDK never makes preview packages eligible for automatic selection.

| Package | Previous | New | Targets | Exact requirement |
| --- | --- | --- | --- | --- |
| [moi-adivery](https://github.com/moi-meta/moi-adivery/blob/v0.3.0/README.md) | 0.2.1 | 0.3.0 | Android | — |
| [moi-channels](https://github.com/moi-meta/moi-channels/blob/v0.2.0/README.md) | 0.1.1 | 0.2.0 | All six | — |
| [moi-charts](https://github.com/moi-meta/moi-charts/blob/v0.1.0-preview.3/README.md) | 0.1.0-preview.2 | 0.1.0-preview.3 | Windows and Android | — |
| [moi-crypto](https://github.com/moi-meta/moi-crypto/blob/v0.2.0/README.md) | 0.1.0 | 0.2.0 | All six | — |
| [moi-csv](https://github.com/moi-meta/moi-csv/blob/v0.2.0/README.md) | 0.1.0 | 0.2.0 | All six | — |
| [moi-datetime](https://github.com/moi-meta/moi-datetime/blob/v0.2.0/README.md) | 0.1.0 | 0.2.0 | All six | — |
| [moi-forms](https://github.com/moi-meta/moi-forms/blob/v0.4.0/README.md) | 0.3.0 | 0.4.0 | All six | — |
| [moi-google-ads](https://github.com/moi-meta/moi-google-ads/blob/v0.2.0/README.md) | 0.1.2 | 0.2.0 | Android | — |
| [moi-google-billing](https://github.com/moi-meta/moi-google-billing/blob/v0.2.0/README.md) | 0.1.3 | 0.2.0 | Android | — |
| [moi-i18n](https://github.com/moi-meta/moi-i18n/blob/v0.4.0/README.md) | 0.3.0 | 0.4.0 | All six | — |
| [moi-icons](https://github.com/moi-meta/moi-icons/blob/v0.3.0/README.md) | 0.2.1 | 0.3.0 | All six | — |
| [moi-markdown](https://github.com/moi-meta/moi-markdown/blob/v0.1.0-preview.4/README.md) | 0.1.0-preview.3 | 0.1.0-preview.4 | Windows and Android | — |
| [moi-metadata](https://github.com/moi-meta/moi-metadata/blob/v0.3.0/README.md) | 0.2.1 | 0.3.0 | All six | — |
| [moi-mpv](https://github.com/moi-meta/moi-mpv/blob/v4.0.0/README.md) | 3.2.2 | 4.0.0 | All six | `moi-playback@0.4.0` |
| [moi-myket-billing](https://github.com/moi-meta/moi-myket-billing/blob/v0.2.0/README.md) | 0.1.3 | 0.2.0 | Android | — |
| [moi-pdf](https://github.com/moi-meta/moi-pdf/blob/v0.2.0/README.md) | 0.1.0 | 0.2.0 | All six | — |
| [moi-playback](https://github.com/moi-meta/moi-playback/blob/v0.4.0/README.md) | 0.3.0 | 0.4.0 | All six | — |
| [moi-secure-storage](https://github.com/moi-meta/moi-secure-storage/blob/v0.2.0/README.md) | 0.1.0 | 0.2.0 | All six | — |
| [moi-settings](https://github.com/moi-meta/moi-settings/blob/v0.2.0/README.md) | 0.1.0 | 0.2.0 | All six | — |
| [moi-sound](https://github.com/moi-meta/moi-sound/blob/v0.2.0/README.md) | 0.1.1 | 0.2.0 | All six | — |
| [moi-spectrum](https://github.com/moi-meta/moi-spectrum/blob/v3.0.0/README.md) | 2.2.0 | 3.0.0 | All six | — |
| [moi-swatches](https://github.com/moi-meta/moi-swatches/blob/v5.0.0/README.md) | 4.1.0 | 5.0.0 | All six | `moi-spectrum@3.0.0` |
| [moi-tapsell](https://github.com/moi-meta/moi-tapsell/blob/v0.2.0/README.md) | 0.1.2 | 0.2.0 | Android | — |

All six means Windows x64, Linux x64, macOS ARM64 and x64, and Android ARM64 and x86-64. Both Android ABIs are included wherever Android appears. Package releases retain their own [licenses and support policies](libraries.md). Windows and Android are the planned stable SDK targets.

## Validation

Run `moi test --suite upgrade` for synthetic conflicts and historical resolver fixtures. Run `moi test --suite package-upgrade` for the published bytes. The latter uses the current CLI with temporary 0.84.0, 0.85.0, 1.0.0-rc.1, 1.0.0-rc.2, 1.0.0 and 1.0.1 identities. The stable SDK accepts all 23 current releases without modifying any published archive. It checks all 112 advertised package and target pairs, restores the graph without a registry, rejects rollback with incompatible pins and then restores the old project. It also runs the current SDK directly for read-only shared and store upgrade previews and offline restores on both Android ABIs. SDK identities other than the running version are resolver simulations.

On 1.0.0, the combined 16-package release ran on Windows x64 and a physical Galaxy A34. See the [release evidence](testing.md#stable-release-coverage) for upgrade, input and rendering coverage.

In RC1 the [release probe](../tests/integration/compat-release.ss) combined all 16 six-target packages. It ran on Windows x64, Linux x64, both Mac architectures and the Android x86-64 emulator. Android ARM64 was build-only. The [preview fixture](../tests/integration/ecosystem.ss) ran on Windows and built for both Android ABIs. The [store fixture](../tests/integration/store-packages.ss) exercised Play Billing with AdMob and Myket Billing with either Adivery or Tapsell. Each pair built with a fresh lock and rebuilt offline. Launch, pause and resume ran on the emulator. These tests avoid live purchases and ad delivery. See [testing](testing.md) for reproduction.

RC2 repeated the published package and rollback checks and ran the combined 16-package release on Windows x64 and a physical Galaxy A34. See the [RC1 validation matrix](../PLAN.md#100-rc1--feature-freeze) for the other hosts and the [RC2 results](testing.md#production-validation) for device, renderer and test limits.
