# Scheme and native packages

[Browse packages](https://github.com/moi-meta/moi-registry/blob/main/PACKAGES.md) or run `moi search`. Use `moi info name` to inspect the source, license, supported targets and exact dependencies. Run `moi add name` from the project directory.

Use packages to share Chez Scheme libraries, UI components and optional native plugins between projects. A package is a ZIP of source libraries, a manifest and an optional `LICENSE`. The consuming project records the exact versions and hashes. You can keep archives alongside your project or host them at HTTPS URLs.

## Install a published package

From a generated project, run the following for the [short sound effects package](https://github.com/moi-meta/moi-sound).

```sh
moi info moi-sound
moi add moi-sound@0.3.0
moi deps
```

Import `moi-sound:sound` to call `sound/load`. Commit the updated `moi.json` with the code that uses the package. Run `moi deps` in a fresh checkout. Check each intended target before choosing a dependency. A package can support fewer hosts than the SDK, even when it contains only Scheme. Preview releases need their full version, for example `moi-charts@0.1.0-preview.4`.

## Upgrade a pinned project

See the [1.1 migration guide](sdk-upgrades.md) for all 24 package versions, earlier SDKs and rollback.

Start with `moi doctor --project . --host-only` to check the selected SDK, entry file, configuration and package archives. Add `--target arm64-v8a` in place of `--host-only` to check the Android tools and package targets. Supply `--flavor NAME` to inspect that flavor's development settings. Use `--offline` to require cached downloads.

Run `moi upgrade --dry-run --project . --target arm64-v8a` from the **destination SDK**. Unlike normal commands, this preview reads the existing SDK pin without switching to it. It reports the proposed pin, resolves direct and transitive packages with the update resolver, and checks archives and conflicts. The SDK caches may fill. The project, lock files and SDK selection stay untouched. An older destination is rejected. A project with no pin can stay unpinned.

Preview shared dependencies first, then each flavor with `--flavor NAME`. A flavor preview uses the shared pins currently on disk. Save the original project and pin in version control before applying the changes. Set the desired `.moi-version`, run `moi update` with the same project, target and registry, then repeat for each flavor. Review the diff, rerun tests and keep the last working SDK installed. To roll back, restore the original files together.

Keep `.moi-version` and `moi.json` in the same commit. Install the [exact SDK](projects.md#pin-a-project-to-an-sdk) first. On a working branch, change the SDK pin, then run `moi deps . --offline` to check the existing graph. A missing download needs an online restore. A rejected SDK range needs a compatible package release.

`moi update` takes newer compatible stable releases for direct registry pins and resolves their exact dependencies. Preview, URL and local pins require an explicit update. Use `moi update NAME@VERSION` for an exact release. Build metadata distinguishes pins but never makes an update newer. For equal precedence, discovery sorts by the full version string in ascending order.

Update shared packages first. For each Android flavor, check both ABIs. Substitute your own flavor name for `store`.

```sh
moi update --flavor store --target arm64-v8a
moi deps . --flavor store --target arm64-v8a
moi deps . --flavor store --target x86_64
moi deps . --flavor store --target arm64-v8a --offline
```

If a flavor needs another version of a shared dependency, select a release that agrees with the shared pin or update its owner first. Each failed edit leaves `moi.json` untouched. To undo a multi-command migration, restore both files together and reopen the project with its original SDK. Builds never consult a live catalog to replace an incompatible pin.

### SDK ranges

`min` is inclusive and `before` is exclusive. A prerelease SDK needs an explicit opt-in. Registry schema 2 adds an optional `candidates` list to the SDK range in entries, native manifests and project pins. Use stable bounds with this list. Each candidate must be a unique prerelease inside the bounds without build metadata.

```json
{"min":"0.85.0","before":"1.1.0","candidates":["1.0.0-rc.1","1.0.0-rc.2"]}
```

This admits those two candidates, including local builds with a `+suffix`. It excludes betas and later release candidates. Use `moi info PACKAGE` to see the list. Older SDKs can still use the [frozen schema 1 catalog](https://moi-meta.github.io/moi-registry/registry-v1.json). SDK 0.85 reads both schemas.

Ranges without a list can opt into a prerelease triplet using a prerelease bound with the same major, minor and patch. For example, `0.71.0` to `1.0.0` excludes both `1.0.0-rc.1` and `1.0.0`. A tested range from `1.0.0-rc.1` to `2.0.0` includes later 1.0.0 candidates and 1.x stable releases. It excludes `1.0.1-rc.1`. The registry may narrow a native manifest’s range and targets. It cannot expand either.

Legacy `(moi playback)` honors explicit pins. Missing media packages come only from the bundled snapshot. The SDK prefers the historical versions when compatible and otherwise selects a compatible stable, self-contained release for the target. For reproducible upgrades, pin `moi-playback` and `moi-metadata` explicitly.

## Create a library

A [package-defined form](extensions.md) is a regular exported Chez macro. Place optional `moi-editor.json` beside `moi-package.json` to supply signatures, examples and editing rules. Set an SDK minimum of 0.71.0 or higher for archives containing this file. Older versions stay available through their existing pins.

Put this in `Amounts/moi-package.json`.

```json
{ "name": "amounts", "version": "1.0.0" }
```

Create `Amounts/src/amounts.sls`.

```scheme
(library (amounts)
  (export add-tax)
  (import (chezscheme))
  (define (add-tax amount percentage)
    (+ amount (* amount (/ percentage 100)))))
```

Run `moi package Amounts --format library`. The command prints a path under `build/libraries/` and the archive’s SHA-256 digest. Copy the ZIP to `Counter/vendor/amounts-1.0.0.zip`. Keep the ZIP outside `assets/` so it does not ship with your app.

## Import it

Run `moi add Counter/vendor/amounts-1.0.0.zip --project Counter` from the parent directory. Inside a project, omit `--project`. Local paths are resolved from the current directory and saved relative to the project. An HTTPS URL needs `--sha256` with the digest from the publisher. Use `moi update path/to/new.zip` to replace an existing pin and `moi remove amounts` to remove it. Each command validates the resulting dependency set before replacing `moi.json`.

To make the same change by hand, add the following field to `Counter/moi.json`, replacing the placeholder with the 64 hexadecimal digits printed by the command.

```json
"dependencies": {
  "amounts": {
    "version": "1.0.0",
    "source": "vendor/amounts-1.0.0.zip",
    "sha256": "<digest>"
  }
}
```

Run `moi deps Counter` to check all pins without compiling. Add `amounts` to the import list in `main.moi`. `(amounts/add-tax 100 17)` now evaluates to `117`.

Only use trusted packages. The hash verifies the archive against the pin you supply. Scheme macros can execute during compilation. Concurrent downloads of the same archive verify the winning cache entry before reuse. HTTPS archives are cached by digest under `moi-cache/libraries` in the SDK. Local files are resolved relative to `moi.json`. A changed archive, incorrect version, namespace collision or missing requirement fails before compilation. When editing by hand, update the version, source and digest together.

## Rules

- Use lowercase ASCII names starting with a letter, followed by letters, digits or hyphens. The package owns its namespace. For example, `(amounts tax)` lives at `src/amounts/tax.sls`. Use only `.sls` files under `src/`. The framework and standard Scheme namespaces are reserved.
- A library can declare `"requires": {"amounts": "1.0.0"}`. Registry installs resolve these pins automatically. When adding a standalone ZIP, install its dependencies first or pass `--registry` to resolve them. A single exact version of each must satisfy all requirements.
- Include at most 512 entries and 8 MiB uncompressed per archive. Application builds copy each package’s `LICENSE` into `NOTICES.txt`. Packages cannot provide build scripts. Native plugins may contain the declarative inputs described below.
- `check`, `test`, `build`, `run`, `dev` and project releases use the same pins. Restart live development after changing dependencies. The [integration test](../tests/integration/libraries.ss) shows a project with two packages.

## Test dependencies

The [testing toolkit](testing.md#testing-an-app) ships with the SDK. Use `moi add NAME --dev` for additional test-only dependencies. `moi test` and `moi deps` verify the full graph. App builds, checks, live sessions and releases skip test-only archives before downloading or extracting them. Import test libraries from files in `tests/`. Updating a direct pin preserves its scope.

The lock records `dev: true` on explicitly requested test roots and recomputes `testOnly: true` on every pin reachable exclusively through them. An application dependency always wins if both scopes share a library. One exact version still has to satisfy both scopes. Remove and add a direct dependency to change its scope.

## Package assets

Declare individual public files relative to the package's `assets/` directory in `moi-package.json`. Both `moi publish` and `moi package --format library` include only listed files. Use the same names at every display scale.

```json
{ "name": "symbols", "version": "0.1.0", "assets": ["ui/dot.svg", "body.ttf"] }
```

In a `.moi` file importing `moi/canvas`, call `(canvas/svg "packages/symbols/ui/dot.svg" bounds tint)`. Use `canvas/asset-bytes` for raw data. The namespace is `packages/<package>/<declared path>`. Keep this path free in the app. Importing any library in that namespace activates its declared files and the required SVG or GIF decoder. An unimported dependency contributes no assets. Restart live development after changing asset imports. Project Android exclusions apply only to app assets.

Paths use lowercase ASCII letters, numbers, dashes and underscores with forward slashes. Begin each segment with a letter or digit. The [allowlist](../tools/cli/libraries.ss) includes fonts, pictures, audio and data. Packaging a font or a data format does not add a renderer for it. Linked files, duplicate declarations, unsafe names, missing files and extra archive assets fail verification. The existing per-package size and entry limits apply. Include any required notices in LICENSE.

## Native plugins

A package can expose a Scheme interface backed by C. Keep bindings under `src/` and add `LICENSE`, `native/plugin.c` and a `native` object to `moi-package.json`. A minimal manifest looks like this.

```json
{
  "name": "sample",
  "version": "1.0.0",
  "native": {
    "abi": 2,
    "sdk": { "min": "0.46.0", "before": "1.0.0" },
    "targets": {
      "windows-x64": {}, "linux-x64": {}, "macos-arm64": {}, "macos-x64": {},
      "android-arm64-v8a": {}, "android-x86_64": {}
    },
    "permissions": []
  }
}
```

The SDK range has an inclusive lower bound and an exclusive upper bound. Only list supported targets. Android permission names such as `android.permission.VIBRATE` are printed during verification and included when building the plugin. Runtime permission prompts remain the app's responsibility. The installer accepts no shell, Gradle or CMake instructions from a package. Only install trusted plugins. Native code runs with the application's privileges.

See [platform sources](plugins.md#platform-sources) for Windows C++, macOS Objective-C, Android Java and resource files, and system libraries.

Put shared C11 source and header files directly in `native/`, with optional platform files in `native/windows/`, `native/linux/`, `native/macos/` and `native/android/`. Use distinct lowercase file names. Include `moi_plugin.h` and define a `const MoiPluginV2 moi_sample_plugin` descriptor. Replace hyphens in the package name with underscores. In `init`, use `moi_plugin_bind` to register package-prefixed foreign procedures. The [header](../platforms/shared/include/moi_plugin.h) defines optional foreground, SDL event, redraw, draw, reset and shutdown hooks. The [integration test](../tests/integration/native-services.ss) creates a plugin from scratch.

An import of a library in the package's namespace activates its native code. An unused pin does not activate the plugin. Restart `moi dev` after changing the native dependency set. Run `moi deps MyApp --target windows` or select an Android ABI to check target support.

### Android plugin fields

Add an `android` object under `native` in an ABI 2 manifest. Continue declaring Java sources, resources and target ABIs as before. Packages can include this block even when an app has no flavors.

```json
{
  "maven": ["example.tiles:widget:1.2.0"],
  "constraints": ["example.tiles:common:1.1.0"],
  "repositories": {"example.tiles": "https://maven.example.org/releases"},
  "minSdk": 26,
  "compileSdk": 35,
  "initializer": "demo.tiles.Startup",
  "views": {"tile": "demo.tiles.Tile"},
  "metadata": {"demo.tiles.CLIENT": "$client"},
  "placeholders": {"widgetClient": "$client"},
  "permissions": ["demo.tiles.BIND"],
  "queryPackages": ["demo.tiles.service"],
  "queryActions": ["demo.tiles.SHOW"]
}
```

Coordinates here are illustrative. See [a real AAR dependency](../tests/fixtures/distributions/sample-ocean/moi-package.json). Every field is optional. The highest required minimum API wins, with a floor of 26. The installed compile SDK is 35. Applications can set `androidTargetSdk` to 35 or 36. Metadata and placeholder strings are literal or refer to a public distribution setting with `$`. Metadata values enter the manifest via generated placeholders. Invalid names, conflicting definitions and missing settings fail. AAR manifests still go through Android’s merger. Inspect them for additional permissions and exported components.

The [lock procedure](distribution.md#android-dependency-locks) covers explicit version selections for conflicting transitive modules and custom repository approval.

Each `views` key names one [Android view provider](native-views.md) with a public no-argument Java constructor. Two packages cannot own the same key in one build. For an Android Java-only target with an initializer or view and no C API, omit the C descriptor. The SDK generates an empty ABI 2 descriptor. The [Grove package](../tests/fixtures/distributions/sample-grove) demonstrates this path. Application initialization and provider mounts are separate callbacks.

Android [release builds](distribution.md#shrinking-and-crash-reports) honor AAR consumer rules. moi also keeps selected plugin Java bridge classes and their nested classes by source path, plus staged Android resources that a plugin can look up by name. Match the Java filename and package path to the class. Put library rules in the AAR where possible. Starting with moi 0.65.0, two optional arrays under `native.android` cover specific gaps.

- `"keepClasses": ["demo.tiles.ReflectiveFactory"]` preserves the named class, its members and nested classes for JNI or reflection. Prefer ordinary Java references for statically reachable code.
- `"optionalClasses": ["demo.optional.UnusedAdapter"]` suppresses a missing-class warning for that exact type. Use it only after confirming the app never takes that optional code path. It neither installs the class nor makes a required dependency optional.

Both fields require fully qualified class names. Wildcards and raw rules are rejected. Set the package’s minimum moi version to at least 0.65.0 when using either field. Test each affected ABI and flavor in release mode.

### Pinned native archives

A native manifest may add `shared` archives and per-target `archives`. On macOS, map the regular file for each CPU to `runtime/libNAME.dylib` and load it from [the signed app bundle](plugins.md#platform-sources). Each is an array of objects with `url` (HTTPS ZIP, 7z on Windows or tar.gz on Linux and macOS), `sha256` and `files`. Map literal archive members to `include/path/name.h`, `notice/name.txt` or, for target-specific binaries, `runtime/name.dll` on Windows and `runtime/libname.so` on Android. Keep headers private to the package. Put any additional attribution and distribution terms in `LICENSE`. The build includes selected notices in `NOTICES.txt`.

Linux targets can map a regular file to `runtime/libexample.so.2` and list `"links": ["libexample.so.2"]`. Match the ELF SONAME. The executable loads these libraries from its adjacent `lib/` directory. Only explicitly mapped files are extracted. Archive symlinks are rejected for selected members.

Windows targets can specify `"exports": {"example.dll": ["example_init"]}` to link C imports with delay loading. Android targets can specify `"links": ["libexample.so"]`. Declare every runtime dependency that needs to ship, including libraries loaded indirectly. The CLI rejects conflicting names and checks binary architectures. Only imported plugins fetch archives for a build. Downloads are limited to 256 MiB and checked by digest on every use under `moi-cache/artifacts`. No package-supplied install commands run. Review native code and its dependencies as carefully as your own code.

## Android purchases and banners

The [live catalog](https://moi-meta.github.io/moi-registry/) offers five optional Android packages for arm64-v8a and x86_64. Each sample has a complete `moi.json` and `main.moi`. Use the matching store flavor from that sample. The commands below use the versions with packaged editor help and support SDK 0.85.0, both candidates and stable 1.0.0.

| Package and sample | Install in the sample | Import | Purpose |
| --- | --- | --- | --- |
| [Google Play Billing](https://github.com/moi-meta/moi-google-billing/tree/v0.3.0/example) | `moi add moi-google-billing@0.3.0 --flavor play` | `moi-google-billing:billing` | One-time purchases, restoration and acknowledgement |
| [AdMob](https://github.com/moi-meta/moi-google-ads/tree/v0.3.0/example) | `moi add moi-google-ads@0.3.0 --flavor play` | `moi-google-ads:ads` | Fixed-size banners and Google UMP privacy options |
| [Café Bazaar](https://github.com/moi-meta/moi-cafebazaar-billing/tree/v0.2.0/example) | `moi add moi-cafebazaar-billing@0.2.0 --flavor bazaar` | `moi-cafebazaar-billing:billing` | One-time purchases and inventory restoration |
| [Myket Billing](https://github.com/moi-meta/moi-myket-billing/tree/v0.3.0/example) | `moi add moi-myket-billing@0.3.0 --flavor myket` | `moi-myket-billing:billing` | One-time purchases and inventory restoration |
| [Adivery](https://github.com/moi-meta/moi-adivery/tree/v0.4.0/example) | `moi add moi-adivery@0.4.0 --flavor myket` | `moi-adivery:ads` | Inline and docked banners with separate application and placement IDs |
| [Tapsell](https://github.com/moi-meta/moi-tapsell/tree/v0.3.0/example) | `moi add moi-tapsell@0.3.0 --flavor myket` | `moi-tapsell:ads` | Inline and docked mediation banners |

On moi 0.64.0, keep the 0.1.0 Adivery pin. When upgrading to 0.65.0, select 0.2.0 for its two optional MBridge declarations. The underlying Adivery SDK stays at 4.10.0.

Make sure each selected build can resolve its imports. Keep Android-only libraries out of shared desktop code. Myket needs an explicit `androidRepositories` entry for `ir.myket` at `https://maven.myket.ir`. Its billing SDK includes an advertising ID dependency even without a banner provider. Review the [dependency locks](distribution.md#android-dependency-locks) and merged permissions for each release.

Both billing packages use a keyed `billing/session` in a root stack. Send numbered requests from user actions and handle [native view events](native-views.md) in the reducer. Treat events as notifications and verify transactions independently before granting access. Use test accounts, test placements and vendor-specific consent flows when evaluating the samples.

## Short sound effects

Run `moi add moi-sound` and place a short WAV file at `assets/sounds/complete.wav`. The [plugin](https://github.com/moi-meta/moi-sound) uses SDL3 directly and works independently of the media packages. Preload a clip on the app thread, then start a voice in response to a user action.

```scheme
(import moi-sound:sound)

(def clip (sound/load "sounds/complete.wav"))
(def effects (sound/group 'effects))

(defn confirm! []
  (when clip
    (sound/play! clip :group effects :volume 0.55)))
```

Each call starts a separate voice. Keep the handle to stop or fade a loop, and use `(sound/mute! effects)` to silence the group. Loading and playback can return `#f`, so the UI should still work when audio is unavailable. Use `(sound/unload! clip)` when the clip is no longer needed. [Daybreak](../examples/daybreak/main.moi) loads on opt-in and releases the clip on opt-out.

## Upgrading native plugins

From SDK 0.73.0, all native packages must use [plugin ABI 2](plugins.md#migrating-a-native-plugin). The active catalog excludes older Spectrum and Swatches versions. Use a named update for the direct dependency, since a batch update skips versions absent from the catalog.

- For Swatches, run `moi update moi-swatches`. Swatches 6.0.0 brings in Spectrum 4.0.0 automatically.
- For Spectrum alone, run `moi update moi-spectrum`. If both packages are direct pins, mark Spectrum `"indirect": true` in `moi.json`, update Swatches, then run `moi add moi-spectrum` to make it direct again.
- For mpv, run `moi update moi-mpv`. Version 5.0.0 pins moi-playback 0.5.0. If both are direct registry dependencies, use `moi update` to upgrade them together. Projects using playback alone can run `moi update moi-playback`.

Run `moi deps .`, review the new pins, then restart the development host. No Scheme API changes are needed for these upgrades from SDK 0.72.0. The [previous catalog](https://github.com/moi-meta/moi/blob/v0.72.0/registry/registry-v1.json) and published archives remain available.

## Migrating media projects

Since SDK 0.46.0, playback and metadata are independent packages. The SDK includes the provider interface and compatibility imports. The native implementations come from signed package releases.

| To use | Run in the project | Import in a `.moi` file |
| --- | --- | --- |
| Tags, directory listing and cover art | `moi add moi-metadata` | `moi-metadata:metadata` |
| The Windows or Android player | `moi add moi-playback` | `moi-playback:playback` |
| libmpv on Windows, Linux, macOS or Android | `moi add moi-mpv` | `moi-playback:playback` and `moi-mpv:mpv` |

```scheme
(import
  moi-playback:playback
  moi-metadata:metadata
  moi-mpv:mpv)
```

For Scheme libraries, use `(prefix (moi-playback) playback/)` and `(prefix (moi-metadata) metadata/)`. Change the prefix on `display-name`, `directory-entries`, `media-tags`, `cover-art` and `cover-rgba` to `metadata/`. Keep file and folder selection, playback and video calls under `playback/`. Keep playlist and subtitle policy in the application. See [Sona](../examples/sona).

Existing `moi/playback` and `(moi playback)` imports still work. When no explicit pin exists, the CLI stages `moi-playback` and `moi-metadata` from the bundled snapshot. The CLI selects the newest compatible stable release for the target in that snapshot. Linux and macOS also require a playback provider. For the six-target configuration, see [Sona’s project manifest](../examples/sona/moi.json). The first build needs network access or the corresponding SHA-256 verified ZIPs in the SDK cache. No registry lookup or project edit is required. Add explicit dependencies when migrating so the lock data travels with your app.

Use `moi add moi-mpv@5.0.0` for the [moi-mpv package](https://github.com/moi-meta/moi-mpv) with moi 1.1. Use 4.0.0 on moi 0.85 and 1.0. Keep 3.2.2 on SDKs 0.71–0.84 and moi-mpv 3.2.0 on SDKs 0.54–0.70. Use moi-mpv 3.0.0 on SDKs 0.46–0.53. It depends on moi-playback and works without moi-metadata. Restart the development host after changing native packages.

Starting with moi 0.61.0, the registry lists only the current package names. Before upgrading, use your previous SDK to remove old direct pins for `mpv`, `swatches`, `spectrum` and `moi-test`. If you already upgraded, remove those entries and their unused indirect pins from `moi.json` together. Review flavor-specific dependencies too. The CLI no longer resolves `sdk:` sources.

Add the replacements with `moi add moi-mpv`, `moi add moi-swatches` or `moi add moi-spectrum` as needed. Swatches includes Spectrum. Import `moi-mpv:mpv`, `moi-swatches:swatches` and `moi-spectrum:spectrum` to preserve the call prefixes. Tests import `(open moi/test)` and `moi/test/screen` with no extra pin. Use `screen/text` with `expect` for labels and compare `screen/pixel-differences` with zero for images. Run `moi deps` and commit the reviewed project file.

The [registry snapshot](../registry/registry-v2.json) supports offline discovery. Package archive hashes are SHA-256 digests of the ZIP bytes. Native archives are separate downloads. The first build fetches only the headers and selected ABI. Only one plugin may provide `moi.playback` at a given revision. See [playback providers](plugins.md#playback-providers).

To return to system playback on Windows or Android, remove calls to the decoder, drop the `moi-mpv:mpv` import, run `moi remove moi-mpv` followed by `moi add moi-playback` and rebuild. Platform codecs and available features vary by device.

## Authoring

See [Write and publish a moi package](plugins.md) for Scheme, UI and native templates, the plugin lifecycle, reproducible archives and GitHub Releases.

## Current view imports

For new applications use `moi/view` and `moi/view/tree`. The editor and `moi lint` flag retired imports in `.moi` code, including aliases and nested import sets. The SDK keeps older Scheme libraries for existing immutable package releases.

Swatches 6.0.0 uses `moi/view` and Markdown 0.1.0-preview.5 uses `moi/view/tree`. Both ship extended help and require moi 1.1. Use `moi update moi-swatches` or explicitly select `moi add moi-markdown@0.1.0-preview.5`. Review the changed dependency pins. No existing archive was replaced.
