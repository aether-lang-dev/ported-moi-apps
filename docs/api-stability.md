# API stability

Use the status of the **import** to choose an interface. In VS Code or Zed, hover over a library name to see its status. A symbol hover describes the declaration, which can come from another library through a re-export. Check the [capability matrix](capabilities.md) separately before relying on an OS service.

## Library inventory

The [reviewed contract](../api/0.85.0.scm) frozen in 0.85.0 is the 1.0.0 baseline. All 1,527 rows are unchanged. Of the 47 public SDK libraries, 40 are stable, three are experimental and four remain for compatibility. See [how to compare a proposed change](#review-a-change).

| Stable interfaces | Imports |
| --- | --- |
| Models and runtime | `moi`, `moi/async`, `moi/build`, `moi/model`, `moi/reactive`, `moi/state` |
| Views and controls | `moi/controls`, `moi/fields`, `moi/layout`, `moi/motion`, `moi/navigation`, `moi/navigation/ui`, `moi/theme`, `moi/ui`, `moi/view`, `moi/view/tree` |
| Rendering and text | `moi/canvas`, `moi/draw`, `moi/text` |
| Data and communication | `moi/database`, `moi/files`, `moi/http`, `moi/json`, `moi/storage`, `moi/websocket` |
| Platform services | `moi/android`, `moi/camera`, `moi/clipboard`, `moi/device`, `moi/display`, `moi/documents`, `moi/gamepad`, `moi/menus`, `moi/notifications`, `moi/permissions`, `moi/share`, `moi/system`, `moi/window` |
| Host tests | `moi/test`, `moi/test/screen` |

Three **experimental** interfaces need more experience before we promise their complete behavior. Check [release notes](../CHANGELOG.md) when using the diagnostics payload in `moi/diagnostics`, the Android service lifecycle in `moi/media-session` or the explicit Scheme macro library `(moi syntax)`. The ordinary [.moi application grammar](language.md) is part of the stable surface. Importing the optional Scheme library and using the app language are separate choices.

Four **compatibility-only** imports remain available to existing Scheme consumers. They receive fixes and no new features. The app frontend already diagnoses retired UI names. Prefer the replacement even when updating older libraries. No alias was removed in 0.85.0.

| Existing library | Replacement |
| --- | --- |
| `moi/container` | Use `moi/view` for hosting, interaction and composition. Use `moi/ui` for declarative controls. |
| `moi/container/tree`, `moi/ui/tree` | Import `moi/view/tree` for low-level nodes and routing. |
| `moi/playback` | Pin [moi-playback and moi-metadata](libraries.md) explicitly. Use the former for playback and the latter for media tags and cover art. Choose a provider for the target. |

Libraries under `(moi private …)` are implementation details. External packages follow their own release histories. A stable interface can expose a service that is unavailable on some targets. Handle its documented fallback. Stable targets are Windows x64, Android ARM64 and x86-64, and [Linux x64](linux.md). [macOS](macos.md) remains in preview on Apple silicon and Intel.

## Change policy

For the transition to 2.0 only, we are shortening the waiting period below. Existing applications can stay on the signed 1.1.0 SDK. The [roadmap](../PLAN.md#moi-20) separates removal of old interfaces from publication of 2.0 packages. All 1.x releases keep the 1.x contract.

From 1.0, publish compatible additions and deprecations in minor versions. For each deprecation, document the replacement, migration example and earliest removal in the changelog and editor help. Keep stable names and compatibility aliases through the remainder of 1.x. Allow at least two subsequent minor releases and six months after a deprecation announcement before removal at a major boundary. If the window has not elapsed, retain the name. During 0.x follow the [pre-1.0 policy](../README.md#versioning). Experimental interfaces can change in a minor release with explicit migration notes.

The [native contract](plugins.md#native-interface) stays at ABI 2. Package-owned immutable tables must remain valid through shutdown. The host resolves a name, exact revision and minimum table size. Playback, its host and metadata currently use revision 1. A breaking table layout requires a new provider revision. Call plugin lifecycle methods on the SDL thread. Borrow event and renderer arguments only during the call. Reset invalidates dependent resources. Stop producers and join workers before releasing storage on close. A worker may request a coalesced redraw through the wake API. Keep application state and Chez callbacks on their owning thread.

## Review a change

The [1.1 contract](../api/1.1.0.scm) extends the metadata vocabulary and keeps the original Scheme and native interfaces. Use the baseline for the version under review. The previous snapshot remains available for historical comparisons.

```sh
moi tools api-manifest
moi tools api-manifest --output build/proposed.scm
git diff --no-index api/1.1.0.scm build/proposed.scm
moi test --suite contract
```

The check reports the first changed row. Export to a fresh path for a complete diff. Use `--source FILE` to check a different reviewed baseline. Never overwrite an earlier release's baseline. When accepting a change, publish a new versioned file, point the checker at it, and include the compatibility decision, migration notes and tests in the same review.

The [generator](../tools/cli/api-manifest.ss) reads SDK declarations, CLI validators, platform support and public C headers. It cross-checks each export set with Chez and records argument counts, rest parameters, macro signatures and public record operations. Indirect calls can use their published signature. Grammar, event delivery and effect timing also have explicit contract rows. Tests for the application reader, runtime, native providers and release builds cover behavior that a signature comparison cannot prove. Use `moi api export` for a searchable project reference including restored dependencies.
