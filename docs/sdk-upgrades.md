# Upgrade a project to moi 0.85.0

This release freezes the planned 1.0 feature set and prepares packages for two named candidates. You can stay on 0.85.0 while testing the new packages. The [stability guide](api-stability.md) explains which APIs to use in new code.

## Move a working checkout

1. Save your sources, `.moi-version`, `moi.json`, any local packages and `moi-lock/` in version control. Run your tests on the original SDK. Keep it installed. Use a separate working branch for the upgrade.
2. Install [0.85.0](../README.md#installation). From the new SDK, run `moi upgrade --dry-run --project PATH --target windows` and repeat for each target. For Android add `--flavor NAME` for each store. Check both `arm64-v8a` and `x86_64`. A preview can fill the download cache. It leaves the project untouched.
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

- **0.83 and 0.84** already use the current application grammar. The library classifications add guidance. Existing projects can keep compatible 0.x packages on 0.85.0. Select new package versions before testing a 1.0 candidate.
- **0.73 through 0.82** use the [language migration](language.md). On a clean copy run `moi migrate MyApp --from-082 --output MyApp83`. Review cases involving lists, destructuring, custom macros and evaluation order. Run the formatter and tests before replacing your sources.
- **0.61 through 0.72** also require the [ABI 2 upgrade](libraries.md#upgrading-native-plugins). Use explicit package updates for versions absent from the bundled catalog. Keep existing application versions and signing identities separate from SDK changes.
- For older projects, work through the intervening [release notes](../CHANGELOG.md). Use the matching migration command for each earlier grammar. Replace retired package names and the old testing packages before importing `(open moi/test)` and `moi/test/screen`. Automated direct migration from every historical release is outside the tested path.

## Package migration table

The [v2 catalog](../registry/registry-v2.json) retains all 57 earlier entries and adds these 23 releases. [Schema 1](../registry/registry-v1.json) remains frozen for older clients. Each new range starts at 0.85.0, ends before 1.1.0 and explicitly permits 1.0.0-rc.1 and 1.0.0-rc.2. These bounds describe resolver eligibility. The 1.0 binaries still need their own validation. A candidate SDK never makes preview packages eligible for automatic selection.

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

## Rehearsal

Run `moi test --suite upgrade` for synthetic conflicts and historical resolver fixtures. Run `moi test --suite package-upgrade` for the published bytes. The latter uses the current CLI with temporary 0.84.0, 0.85.0, 1.0.0-rc.1, 1.0.0-rc.2, 1.0.0 and 1.0.1 identities. It checks all 112 advertised package and target pairs, restores the graph without a registry, rejects rollback with incompatible pins and then restores the old project. These are resolver simulations.

The [release probe](../tests/integration/compat-release.ss) combined all 16 six-target packages. It ran on Windows x64, Linux x64, both Mac architectures and the Android x86-64 emulator. Android ARM64 was build-only. The [preview fixture](../tests/integration/ecosystem.ss) ran on Windows and built for both Android ABIs. The [store fixture](../tests/integration/store-packages.ss) exercised Play Billing with AdMob and Myket Billing with either Adivery or Tapsell. Each pair built with a fresh lock and rebuilt offline. Launch, pause and resume ran on the emulator. These tests avoid live purchases and ad delivery. See [testing](testing.md) for reproduction.

The candidate phase must repeat installation and real-device checks on the actual candidate binaries. No candidate is published by this rehearsal.
