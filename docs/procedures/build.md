# Build procedure

The `operations/build` command constructs a traceable installation ISO from the project-owned `image/archiso/` profile. A successful build validates the construction controls and publishes a bundle; it does not establish that the ISO boots or qualifies in a VM. No byte-reproducibility claim is made.

## Purpose and qualification boundary

The build captures the Archiso profile, verifies the current official Arch Linux OCI image with Cosign, constructs the ISO with upstream `mkarchiso` inside an ephemeral privileged container under local rootless Podman, and publishes the ISO with its checksum, artifact metadata, and native package manifest. Run evidence is retained separately under `evidence/archiso-build/<run-id>/`.

Boot, installation, and UEFI qualification are outside this procedure. The artifact metadata explicitly records that boot qualification has not been performed.

### Reduced live profile and identity

The [approved live-package audit](iso-size-and-live-branding.md) retains 62 x86_64 declarations and removes 69 inherited declarations. [ADR 0019](../adr/0019-shared-symbol-and-live-splash.md) adds `plymouth` separately for the live boot splash, bringing the current declaration count to 63; the audit remains the historical reduction baseline. The profile boots through `uefi.systemd-boot` only; firmware, Ethernet/Wi-Fi, OpenSSH, Vim, native installation tools and minimal FAT/ext4/Btrfs rescue remain. Build-host Archiso dependencies are not live declarations: removal of live mtools or GRUB does not remove host construction tools. Compression is unchanged.

Output identity is `mirroros-YYYY.MM.DD-x86_64.iso`, label `MIRROROS_YYYYMM`, publisher `MirrorOS`, application `MirrorOS Live/Rescue`, and live hostname `mirroros`. Date evaluation still uses `SOURCE_DATE_EPOCH`. Technical `install_dir=arch` and Archiso parameters stay upstream-compatible. The regular `/etc/os-release` overlay identifies MirrorOS with `ID_LIKE=arch`; `/usr/lib/os-release` remains package-owned. Archiso 91 copies the overlay before package installation and appends image fields to the effective os-release. Inspect the built root to confirm that the override survived; this does not change the target installed independently by pacstrap.

Before accepting a reduced artifact, inspect **actual resolved manifests**, not only declarations:

```sh
MIRROROS_BASELINE_BUNDLE='/absolute/path/to/baseline-bundle' \
MIRROROS_REDUCED_BUNDLE='/absolute/path/to/reduced-bundle' \
bats tests/image/live-profile.contract.bats
```

The bundle contract verifies checksums, retained declarations and dependency tools, every approved cut's absence, and preservation of all baseline firmware/microcode packages. Without both bundles it explicitly skips the manifest check. A removed package that reappears as a dependency blocks the cut pending audit review; do not force package removal. Compare package versions, source/tool versions and cache conditions before interpreting size or duration. Build success alone does not qualify these capabilities. Builds require explicit authorization; attended acceptance and measurements belong to [the live-profile procedure](iso-size-and-live-branding.md).

## Invocation

Run the command by path from any working directory; it does not need to be installed on `PATH`.

| Invocation | Behavior |
| --- | --- |
| `operations/build` | Builds with the shared rootless Podman volume `mirroros-pacman-cache` used for the live profile's Pacman package cache. |
| `operations/build --no-cache` | Builds without mounting the shared cache volume; it does not remove or change that volume. |
| `operations/build --help` | Prints help and exits `0` without performing construction. It is also available when invoked as root. |

These are the only accepted forms. Unknown, repeated, or combined arguments exit `2` before Podman is invoked or build files are created. Construction must run as a normal user, not root. The shared lifecycle help header currently retains generic “help only” availability wording; this procedure is authoritative for build-specific behavior.

## Prerequisites and privilege boundary

Construction requires all of the following to be installed and usable by the invoking user:

- Configured local rootless Podman with working subordinate UID/GID ranges. See [ADR 0035](../adr/0035-rootless-podman-container-engine.md) and the [container package sources](../../capabilities/workflow/containers/sources.md).
- Cosign, Gitleaks, Git, Node.js, `flock`, and `timeout`.
- A readable repository checkout containing `image/archiso/`, `image/archiso/UPSTREAM.md`, and the builder implementation.

On MirrorOS, configure delivers Podman through [`workflow/containers`](../../capabilities/workflow/containers/sources.md) and Cosign and Gitleaks through [`workflow/dev-tools`](../../capabilities/workflow/dev-tools/sources.md).

The builder invokes native `podman --remote=false --syslog=false` even when a remote connection is configured. It does not use the Docker shim or the Compose API socket. Before pulling an image or creating run directories, it rejects root callers and requires `podman --remote=false --syslog=false info --format '{{.Host.Security.Rootless}}'` to report `true`. If it cannot confirm rootless operation, check `podman --remote=false --syslog=false info` and the rootless configuration as the same normal user. Resolve missing prerequisites separately before retrying; the builder does not install tools, change host configuration, or fall back to `sudo` or a rootful engine.

The image signature identity and issuer are maintained in `image/builder/arch-image-signature.conf`. The build pulls `docker.io/archlinux/archlinux:latest` for `linux/amd64`, requires exactly one usable digest, verifies that digest with Cosign, and runs the verified digest. An ambiguous digest or failed verification prevents container creation.

Inside the container, the build performs a full Pacman update and installs Archiso, `librsvg`, and `libcap` from signed official repositories. `librsvg` supplies the build-container renderer; it is not a new live declaration. The installed Archiso package version must exactly match the version recorded in `image/archiso/UPSTREAM.md`. A mismatch stops before ISO construction with status `2`; evaluate and import the upstream change through [the Archiso update procedure](update-archiso.md), then retry explicitly. The build never updates the profile automatically.

### Updating the Cosign identity constants

When the official Arch image project's signing identity changes, retrieve the identity regexp and OIDC issuer from the official [Arch Linux OCI image project README](https://gitlab.archlinux.org/archlinux/archlinux-docker/-/blob/master/README.md). Do not infer or guess either value. Update `image/builder/arch-image-signature.conf` with the reviewed values and comments recording the source URL and retrieval date. Verify the current image digest against those values with Cosign before relying on a build; a failed or ambiguous verification must not be bypassed. Review the configuration change before committing it.

## Source capture and inputs

The fixed input is `image/archiso/`; there are no profile-selection options.

- For a clean repository, the build materializes `HEAD:image/archiso` with `git archive` and records the commit and profile tree identity.
- Any non-ignored working-tree change anywhere in the repository marks the run dirty. In that case the build copies tracked and untracked, non-ignored profile paths, preserves symbolic links, excludes ignored files, and records the profile's dirty-path list. Changes outside the profile still make the run dirty, even if the profile dirty-path list is empty.
- A profile path that is both tracked and ignored, a submodule, or an unsupported filesystem entry (such as a device, socket, or FIFO) is rejected before construction.
- Gitleaks scans the captured profile before a container is created. Findings block construction.

### Embedded MirrorOS code

Besides the profile, the build embeds the MirrorOS code the live environment runs, so `mirroros-install` and its final configure phase work without a repository checkout. The declared list is explicit (no globs): `operations/install`, `operations/configure`, `operations/boot-first`, `capabilities/`, `operations/lib/lifecycle-discovery.sh`, `operations/lib/timing.sh`, `operations/lib/uefi-boot-entry.sh`, `install/`, `hardware/discovery/`, `hardware/rules/`, and `targets/`. `contracts/` and `tests/` are not embedded.

- The code is captured into the private profile copy at `airootfs/usr/local/lib/mirroros/`, keeping the repository-relative layout and file modes, together with `identity.json` (`commit` and `dirty`). Nothing is committed under `image/archiso/airootfs/usr/local/lib/`.
- A clean repository materializes the declared paths from the commit with `git archive`; a dirty one copies the tracked and untracked, non-ignored paths, as for the profile.
- A declared subtree that is missing from the commit (clean) or the working tree (dirty) stops the build with status `2` and names the path.
- The embedded code is part of the captured profile, so the Gitleaks scan above covers it, including configure helpers, steps, package declarations, and native capability files. Configure shares the capture's `identity.json`, commit, and dirty state with the installer.
- Under [ADR 0022](../adr/0022-installer-coexistence-and-uefi-boot-entry.md), the live engine sources the captured `operations/lib/uefi-boot-entry.sh` for explicit UEFI registration. Before base postconditions, it delivers `operations/boot-first` (root-owned, `0755`) and its library (root-owned, `0644`) under the installed `/usr/local/lib/mirroros/operations/`, with `/usr/local/bin/mirroros-boot-first` linked to the command. The profile declares ISO ownership and modes as `0:0:755` and `0:0:644` respectively, independently of checkout modes. No automatic boot-order enforcement is installed; the command requires explicit root invocation.
- After base postconditions pass, the engine copies `operations/configure`, the lifecycle discovery helper, `capabilities/`, and `identity.json` to the installed system's `/usr/local/lib/mirroros/` and creates `/usr/local/bin/mirroros-configure`. This is a root-owned rerun snapshot, not a clone or an automatically updated package. The live image embeds the code, not the complete installed graphical package set; target configure installs missing declared packages through `arch-chroot`.
- `/usr/local/bin/mirroros-install` is a literal symlink in the profile to `/usr/local/lib/mirroros/operations/install`.
- `nodejs` is added to the live package list because discovery normalization runs on Node.js in the live environment, and later plan processing will too.
- `gum` is added unpinned for the interactive `mirroros-install` assistant. Under Story 2.4 DEC-009, ADR 0004's "pinned package version" is interpreted as **recorded and checked**, not a repository snapshot: the bundle's native package manifest records the installed version, and the assistant requires Gum major version `2`, returning `6` with `gum_not_qualified` when Gum is missing or its behavior is not qualified. The actual version is also recorded in the run evidence. This preserves rolling package resolution without changing the builder or ADR.
- `profiledef.sh` explicitly grants mode `0:0:755` to `operations/install`, the discovery and plan orchestrators, `install/confirmation/confirm-plan`, and `install/confirmation/live-startup`; the existing `install/` capture includes the modules, the logo, and the presentation assets. No prototype or Omarchy configurator code is embedded or required at runtime. The root login path (`.zlogin`) starts `live-startup`, which opens the welcome screen only on tty1 and does nothing on a seeded qualification boot. Inspect the built ISO to check executable modes and the package manifest to check the Gum version. Build success alone does not validate live-console rendering; see [Confirmation qualification](test.md#confirmation-qualification).
- The zram-generator and sysctl drop-ins under `install/plan/assets/` ([ADR 0007](../adr/0007-zram-and-hibernation-policy.md)) belong to the installed system and travel only inside the existing `install/` capture as code payload. They are not placed in the live profile's configuration locations, and `zram-generator` is not added to the live package list.

**Capture is not atomic.** Git status checks and working-tree copying happen over time; the repository can change between those operations. Do not edit the checkout while a build is capturing it. The fixed private copy is the only profile mounted into the container, read-only, once capture is complete. A dirty run has reduced traceability: its recorded paths identify changes but do not constitute a content hash of the complete dirty source state.

## Construction and timeouts

The builder creates a run-labeled Podman container with `--privileged` inside the invoking user's rootless namespace; this does not grant host root. It uses `--init` for signal handling and omits `--rm` so cleanup can verify the stopped state before removing the container. Package preparation uses UID 0 inside the container. The builder maps the invoking user to a non-root container UID/GID and runs `mkarchiso` as that user so Archiso can use nested user and mount namespaces. It mounts only the captured profile as a read-only bind and, for the default invocation, the named Pacman cache volume. It does not pass the host environment, an env-file, or credential mounts. `/work` and `/out` remain inside the container. `SOURCE_DATE_EPOCH` is the run start time in seconds and is passed explicitly to `mkarchiso`.

**Limine snapshot tools stage.** Before `mkarchiso`, a stage in the same verified container prebuilds the Limine snapshot tools pinned in `image/builder/aur/limine-tools.json` ([ADR 0003](../adr/0003-storage-and-recovery-baseline.md), [ADR 0008](../adr/0008-installation-engine-execution-boundary.md)). The recipe lists the AUR packaging commit, the upstream commit, and the explicit `makedepends` of each package. The stage needs network access (AUR, GitLab, GitHub, and Maven Central) and runs `image/builder/lib/aur-build.sh` in the container. As root it installs the `makedepends` with `pacman -S --needed`; it then builds each package as an unprivileged user with `makepkg`, without sudoers and without `--syncdeps`, after verifying the AUR commit and replacing the movable `#tag=` source with the pinned `#commit=` and verifying that the build used it. The host recomputes the SHA-256 of each package, checks that the records match the recipe, and writes `packages.json` (name, version, file, SHA-256, AUR and upstream commits). The packages and `packages.json` are placed only in the private profile copy under `airootfs/usr/local/lib/mirroros/packages/`; they are never committed to Git. A pin mismatch or build failure fails the build with status `5` (or `6` when the recipe or the built records do not match) and no ISO is produced. The upstream Gradle dependencies are pinned by version only, which ADR 0003 records as an accepted limitation for Story 3.2.

**Live splash preparation stage.** After the pinned Archiso check and Limine payload placement, the builder copies read-only `/profile` to container-local `/live-profile`. It reads the shared branding sources and Plymouth theme only from that copy's captured `airootfs/usr/local/lib/mirroros/capabilities/` snapshot. Container `rsvg-convert` renders the historical wordmark (1580x320) and shared symbol (320x320); the existing branding `install-assets` helper validates sources, PNG signatures/dimensions, and the complete delivery manifest before publication. Both source digests, renderer version and dimensions enter the manifest. The theme and daemon selection configuration are copied byte-for-byte from the same snapshot. No configure command runs on live. Generated assets remain container-local and outside source control. `mkarchiso` consumes `/live-profile`, including the Limine payload, never `/profile`. A copy, renderer, validation or theme-copy failure stops before `mkarchiso`, records the original status in `live-splash-preparation.log`/execution evidence, and follows the existing diagnostic and cleanup controls. The source capture and its secret-scan boundaries are unchanged; this is not an image-layer secret scan.

The profile declares `plymouth`, inserts its initramfs hook immediately after `udev` without reordering the other hooks, and adds `quiet splash` once to normal systemd-boot and retained GRUB command lines. The Archiso `92-1` import adopts upstream's removal of `kms`, keeps the local omission of `memdisk`, and follows the renamed architecture-specific Memtest86+ EFI binaries. The unchanged Plymouth hook placement does not establish early graphics or splash readiness after the `kms` removal; attended UEFI/OVMF splash qualification remains separate from construction. Retained upstream memtest entries for other architectures do not expand the x86_64 support scope. Root discovery, `%KERNEL_PARAMS%`, serial/NoCloud operation, firmware/kernel display choice, and automatic installer startup remain unchanged. See [live diagnostics and qualification](greeter-plymouth.md#live-splash-preparation-and-recovery) before an individually authorized boot; a successful build or double-based test is not real splash qualification.

Stage output is displayed live and recorded with `tee` in private per-stage logs under `evidence/archiso-build/<run-id>/logs/`. After the build, the native package manifest is extracted from the ISO inside the container, and the effective container mirrorlist is copied into evidence. The exported ISO, manifest, and mirrorlist are checked before the container is removed.

The current operation timeouts are:

| Stage | Limit |
| --- | ---: |
| Image pull | 10 minutes |
| Cosign verification | 10 minutes |
| Package update and build dependency installation | 30 minutes |
| Live splash preparation | 2 minutes |
| Limine snapshot tools build | 60 minutes |
| `mkarchiso` | 120 minutes |
| ISO manifest and mirrorlist extraction | 30 minutes |
| Output export | 15 minutes |
| Individual Podman control requests | 2 minutes |

A timeout is an execution failure, not proof that work inside the container has stopped. When the container may still be active, the builder requests a stop with a 30-second grace period, limits the Podman stop request to 180 seconds, and verifies the stopped state before removal. If stopping or state verification fails, it preserves the container and records recovery guidance rather than force-removing it.

## Outputs, evidence, and permissions

Each run uses an ID of the form `YYYYMMDDTHHMMSSZ-<uuid>`. Existing reserved run paths and symlinked `build/`, `dist/`, or `evidence/` bases are refused; paths are never adopted or overwritten.

| Path | Contents and handling |
| --- | --- |
| `build/archiso/<run-id>/` | Private temporary profile capture and exported construction files. Normally removed during cleanup; retained when safe cleanup cannot be completed. |
| `dist/<run-id>/` | Published bundle created by one atomic directory rename from staging inside `dist/`. Contains the ISO, `SHA256SUMS`, `artifact-metadata.json`, and `pkglist.x86_64.txt`. The checksum file covers the ISO, metadata, and manifest. |
| `evidence/archiso-build/<run-id>/` | Run evidence, including `execution-result.json`, the persistent `run.lock`, stage logs, redacted Gitleaks reports, the copied mirrorlist, and container identity when a container was created. |

Run-specific directories are mode `0700`; run files are mode `0600` and owned by the invoking user. The builder holds an exclusive lock for the run, including cleanup, and does not unlink `run.lock`. Generated build, distribution, and evidence paths are local outputs; preserve the evidence needed for review or recovery.

Artifact metadata records the execution and source identity, clean/dirty state and profile identity, architecture, verified image digest, exact Archiso version, `SOURCE_DATE_EPOCH`, tool versions, Cosign identity and issuer, the `embedded_code` block (ISO path, declared subtrees with per-subtree Git object hashes, or `dirty-path-list` and the embedded dirty-path list for a dirty run), the effective profile `pacman.conf` reference, mirrorlist hash, the `prebuilt_packages` block (ISO path and SHA-256 of `packages.json`, and each Limine package's name, version, file, SHA-256, AUR commit, and upstream commit), ISO name/size/SHA-256, manifest, control outcomes, traceability limitations, and the absence of boot qualification. New records report `podman` in `construction.tool_versions`; legacy metadata with `docker` remains valid. The native package manifest records installed package names and versions, not per-package repository origin. Compare manifests between runs to review rolling-resolution changes; do not infer repository attribution from them.

## Secret-scan scope

The build scans the captured profile before construction and scans MirrorOS-created run content, including permitted logs, records, evidence, and staged bundle records. Gitleaks reports are redacted. A finding blocks publication and the relevant logs and report are retained privately for review. A missing scanner is an unmet prerequisite; a scanner execution failure is an operation failure. Either blocks publication.

The build does **not** extract or scan ISO, SquashFS, initramfs, or UEFI FAT layers for secrets. Reading the ISO to extract the native package manifest is a separate construction step, not a secret scan. A clean report is not proof that the complete ISO contains no secrets.

This is the proposed interpretation of architecture staging-tree language and PRD NFR7 for this artifact: “staging” means the captured MirrorOS profile and the run's MirrorOS-created content, not every upstream image layer. See [ADR 0001 — MirrorOS-Created Build Secret-Scan Scope](../adr/0001-build-secret-scan-scope.md), accepted at the maintainer review checkpoint.

## Cache management

The default build mounts the shared `mirroros-pacman-cache` volume at `/mirroros-pacman-cache` and points the live build's Pacman package cache at it. The volume lives in the invoking user's rootless Podman storage (MirrorOS defaults to `~/.local/share/containers`), not in the checkout or the run workspace. Package preparation uses a separate container-local cache. `--no-cache` omits the shared mount and leaves the volume untouched. Cache contents can affect download reuse, but do not pin rolling repository state or promise identical package resolution across runs.

Remove the cache only when it is unused and removal is explicitly intended:

```sh
podman --remote=false --syslog=false volume rm mirroros-pacman-cache
```

Do not add `--force`. The build and recovery procedure never remove the shared volume.

## Outcomes

| Status | Meaning |
| ---: | --- |
| `0` | Build controls passed and the bundle was published. This does not mean the ISO was boot-qualified. |
| `2` | Invalid invocation, unmet prerequisite, rejected signature/version, or a Gitleaks finding. |
| `3` | Explicit cancellation status defined by the lifecycle convention; the build command does not currently use it. |
| `4` | Execution completed but verification is not ready; the build command does not currently use it. |
| `5` | Construction, upstream operation, timeout, scanner execution, or cleanup failure. A bundle published before a later failure is retained and reported as published-but-failed. |
| `6` | Damaged or incomplete checkout, or an internal document/bundle contract failure. |
| `130` | Interrupted by `SIGINT`; cleanup is attempted and evidence is retained. |
| `143` | Interrupted by `SIGTERM`; cleanup is attempted and evidence is retained. |

The first primary failure or signal status takes precedence over a later cleanup failure. A second signal can interrupt cleanup; the command warns that resources may remain. Inspect the recorded leftovers and recovery guidance. Never interpret a published directory alone as proof that every final scan and cleanup control passed; review `execution-result.json`.

## Recovering a previous run

Recovery is manual and applies only to resources positively tied to one run. Do not use it to recover, adopt, or remove resources from another run.

1. **Identify the run and ensure it is no longer active.** Use the reported run ID and inspect `evidence/archiso-build/<run-id>/execution-result.json` and `run.lock`. The lock file remains after the run; do not unlink it. Check whether the lock is held, for example with `flock -n evidence/archiso-build/<run-id>/run.lock true`. If it is held, stop: the build or cleanup may still be running. Do not recover concurrently.
2. **Confirm identity and authorization.** Read `container-identity.json` and require `"engine": "podman"`. Do not reinterpret legacy Docker identities as Podman resources. Use native `podman --remote=false --syslog=false` as the normal user who ran the build, with the same local rootless storage. Inspect the exact recorded container ID and verify both labels, `org.mirroros.stage=build` and `org.mirroros.run-id=<run-id>`, before acting. Do not identify a container by a guessed name alone.
3. **Refuse incomplete evidence.** If the run evidence directory, lock, execution result, or required container identity is missing, unreadable, or inconsistent with the resource, do not stop or remove a container based on assumptions. Preserve what exists and escalate for maintainer review.
4. **Preserve diagnostics before removal.** Save output from the recorded container ID under that run's evidence directory with private permissions, then run a redacted Gitleaks scan over the retained evidence and keep its report. Do not overwrite existing records or discard a finding. If the evidence cannot be preserved and scanned, do not remove the container.
5. **Stop only after confirming its state.** If the verified container is paused, unpause that exact ID only after confirming authorization and identity. If it is active, request `podman --remote=false --syslog=false stop -t 30 <container-id>` under a 180-second client deadline. Inspect the same ID and require `created`, `initialized`, `stopped`, or `exited` before removal. If stop or verification fails, leave it in place for further authorized recovery; never force removal.
6. **Remove only the verified stopped container.** After diagnostics are preserved and scanned, remove the exact recorded ID with `podman --remote=false --syslog=false rm <container-id>`. Do not remove another run's resources or the shared Pacman cache volume. Keep the run evidence and published bundle for review.

If the required identity or evidence is absent, the safe outcome is refusal to remove resources—not guessing, adopting, or deleting them.
