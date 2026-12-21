# Package validation for moi 1.0

For app upgrades, follow [Upgrade a pinned project](libraries.md#upgrade-a-pinned-project). This page tracks the package work for [0.85.0](../PLAN.md#0850--api-stabilization-and-ecosystem-migration).

## Inventory

The [0.84.0 snapshot](../registry/registry-v1.json) has 57 releases from 23 packages. Every range ends before 1.0.0. All twelve current native archives also have an exclusive 1.0.0 bound. The following versions are the migration starting points, with the targets currently advertised. None has been certified for 1.0.

| Published packages | Interface | Required targets |
| --- | --- | --- |
| `moi-csv@0.1.0`, `moi-datetime@0.1.0`, `moi-pdf@0.1.0` | Scheme, zone data and embedded font assets | All six |
| `moi-settings@0.1.0` | Scheme with named schema rows | All six |
| `moi-crypto@0.1.0`, `moi-secure-storage@0.1.0` | Native ABI 2 | All six |
| `moi-channels@0.1.1`, `moi-forms@0.3.0`, `moi-i18n@0.3.0`, `moi-icons@0.2.1` | Scheme | All six |
| `moi-charts@0.1.0-preview.2`, `moi-markdown@0.1.0-preview.3` | Scheme previews | Windows and both Android ABIs |
| `moi-swatches@4.1.0` | Scheme, requires `moi-spectrum@2.2.0` | All six |
| `moi-spectrum@2.2.0` | Native ABI 2 | All six |
| `moi-playback@0.3.0`, `moi-metadata@0.2.1`, `moi-sound@0.1.1` | Native ABI 2 | All six |
| `moi-mpv@3.2.2` | Native ABI 2, requires `moi-playback@0.3.0` | All six |
| `moi-adivery@0.2.1`, `moi-google-ads@0.1.2`, `moi-google-billing@0.1.3`, `moi-myket-billing@0.1.3`, `moi-tapsell@0.1.2` | Native ABI 2 | Both Android ABIs |

The six targets are Windows x64, Linux x64, macOS ARM64 and x64, Android ARM64 and x86-64.

## Publication checklist

1. Keep a working 0.73.0 project, its SDK pin, dependency hashes and old catalog. Verify it still restores with its pinned SDK. Keep old catalogs available to clients that accept only numeric bounds.
2. Verify new releases against the declared SDK minimum, 1.0.0-rc.1, the final 1.0.0 build and its first maintenance build. Use a staged catalog before publication. Test stable and candidate selection separately. Narrow any unverified claims.
3. Run host tests and a release consumer for every advertised target. Exercise direct ABI 2 registration through Spectrum, provider negotiation, lifecycle and teardown, plus absence of unused plugins. Check both explicit and legacy media imports. Verify dependency-free builds and offline restores.
4. Publish providers before dependents. Change the exact Spectrum pin in Swatches and playback pin in mpv. Check Google and Myket flavors separately with their matching billing and ad packages. Review Android dependency locks, hashes, R8 and provider isolation on both ABIs.
5. Release new immutable versions, including fresh catalog entries for Scheme packages. Keep every old archive, digest and tag. Verify the advertised range against the packed manifest, restore from a clean cache and roll back to the original project.

## Rehearsal

Run `moi test --suite upgrade`. The test creates temporary SDK directories and a private fixture catalog. It runs the CLI under 0.71.0, 1.0.0-rc.1, 1.0.0 and 1.0.1 identities. To use the historical resolver for the first and last steps, pass `--source PATH` pointing to a trusted v0.71.0 checkout. The other identities simulate future versions using today’s code.

This tests archive and graph validation, generated manifests, conflicting requirements, rollback and offline restores. The synthetic native package exercises manifest checks only. Native execution and compatibility of the real 1.0 packages remain part of the publication checklist.
