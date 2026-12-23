# ADR 0053: Prebuilt Local Packages in the ISO

## Identifier and title

- **Identifier:** `0053`
- **Title:** Prebuilt Local Packages in the ISO

## Status

`Accepted`

The maintainer approved this approach, and a cache for unchanged packages, on 2026-12-23.

## Date

`2026-12-23`

## Context and question

Configure compiles Reel and its Hyprland plugin on the installed system ([ADR 0049](0049-screen-recording-with-reel.md)). During an installation this happens after the disk has been erased. How can an installation avoid this compilation without changing how installed systems are updated?

## Constraints and decision criteria

- An installation must not depend on compiling software after the disk has been erased ([ADR 0052](0052-btrfs-systemd-boot-default-and-limine-retirement.md)).
- The binaries must come from the same reviewed recipes and patches as a local build.
- The installed system gets current Arch packages, which can be newer than those of the ISO build. The plugin only loads into the exact Hyprland build it was compiled for, and the editor uses Qt private interfaces.
- Do not add a package repository, signing keys, or hosting.

## Alternatives considered

1. **Compile after the first boot.** It moves the wait and the possible failures to the user's first session.
2. **Publish a MirrorOS package repository.** It would also speed up updates, but needs signing, hosting, and a trust policy.
3. **Make Reel optional.** Whoever selects it still waits.
4. **Compile during the ISO build and embed the packages (chosen).**

## Evidence

- `desktop/recording` took 8 min 54 s of a 27 min configure phase in the reference VM on 2026-12-23 (run `20261223T214403Z-f7e994a9-30bf-4637-92b2-2e4d6ad5c894`). This includes downloads; the log does not separate them.
- The two packages take about 7.6 MB together.
- `reel-editor` 0.7.0-5 references the `Qt_6_PRIVATE_API` symbol version.

## Decision

- `image/builder/prebuilt-packages` lists the recipes to embed, and for each one the official dependencies whose exact version its binary needs. It starts with `reel` and `reel-hyprland-plugin`. Adding a recipe with these same rules is routine and needs no new ADR.
- The ISO build compiles them in its verified container, as a user without sudo, before `mkarchiso`. Root only installs signed official packages. The packages and `prebuilt.tsv` are embedded in the MirrorOS code directory and are never committed.
- An installation uses an embedded package only when its version, its recipe digest, and those exact dependency versions match. Otherwise configure compiles that package as before. A damaged package or list stops configure with status `6`; it never falls back to compiling.
- Compiled packages are cached in the builder user's cache directory. The key covers the recipe, its patches, the build script, and the exact versions of the direct dependencies. `--no-cache` compiles them again.
- Installed systems do not receive the embedded packages. Reruns and maintenance keep compiling from the recipe.

This narrowly amends the ADR 0049 rule that builds the plugin during configure. Its exact-commit check does not change.

## Consequences and trade-offs

- An installation from a recent ISO does not compile Reel. With an older ISO, a Qt or Hyprland update in Arch brings back the compilation of the affected package; a new ISO avoids it.
- ISO builds take longer when a package is not cached, and need its upstream sources.
- The SHA-256 detects damage, not tampering: it travels in the same ISO as the package. Trust in the packages is trust in the ISO.
- The build dependencies stay installed, because later updates compile on the installed system.

## Replacement or reversal boundary

Remove the list entries to return to compilation during configure. A shared package repository, or using embedded packages outside an installation, needs a new decision.

## Required validation

- Automated tests cover reuse, a changed dependency, a damaged cache entry, `--no-cache`, and a build failure; and in configure, a match, a version difference, a recipe difference, and a damaged package.
- A new ISO installs the default option in the reference VM without compiling Reel or its plugin.

## References

- [Architecture](../architecture.md)
- [ADR 0008: Installation Engine Execution Boundary](0008-installation-engine-execution-boundary.md)
- [ADR 0049: Screen Recording with Reel](0049-screen-recording-with-reel.md)
- [ADR 0052: Btrfs with systemd-boot by Default and Limine Retirement](0052-btrfs-systemd-boot-default-and-limine-retirement.md)
- [Build procedure](../procedures/build.md)

## Superseded by

`None`
