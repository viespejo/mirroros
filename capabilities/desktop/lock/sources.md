# Lock and idle sources and ownership

## Providers

hypridle comes from the Arch `extra` repository. hyprlock was selected for Story 4.3 after the guest prototype
(DEC-019), and now ships as the local `hyprlock-mirroros` package under
[ADR 0031](../../../docs/adr/0031-patched-hyprlock-native-fingerprint.md). It renders the lock surface
(`ext-session-lock-v1`), uses native fprintd outside PAM for fingerprints and keeps the byte-identical packaged
`/etc/pam.d/hyprlock` service for passwords; hypridle owns idle detection, logind Lock/sleep requests and idle
inhibition, and honours Wayland and logind idle inhibitors. The shell's runtime-only Stay Awake indicator (plan 02-31)
is one more idle-inhibit client: while it is on, a logind idle inhibitor prevents only the idle steps (lock, screen off and
suspend), except the screen off of a session that is already locked; lock before sleep, on lid close and through
`loginctl lock-session` is unchanged, and the shell never becomes the idle manager. MirrorOS code never
handles credentials and the desktop shell has no lock or PAM code
([ADR 0012](../../../docs/adr/0012-owned-quickshell-desktop-shell.md), bounded provider-patch exception in ADR 0031).
hypridle remains rolling; hyprlock is maintained manually as described below.

### Patched hyprlock provenance

- Base: upstream hyprlock `0.9.7`, derived from the
  [Arch `0.9.7-2` recipe](https://gitlab.archlinux.org/archlinux/packaging/packages/hyprlock/-/blob/0.9.7-2/PKGBUILD),
  not from the development host. Recipe and reference-VM build evidence are recorded under ignored
  `evidence/lock/lab-02-39/`.
- Source: `https://github.com/hyprwm/hyprlock/archive/v0.9.7/hyprlock-0.9.7.tar.gz`, SHA-256
  `01145790570ffabd31e9b528c517bdccae76f36e72d733f00c2696d9c3bf2c88`.
- Owned derivation: [hyprlock/PKGBUILD](hyprlock/PKGBUILD), `hyprlock-mirroros 0.9.7-2.6` (initial four-patch
  candidate `0.9.7-2.1`; fifth authentication patch in `0.9.7-2.2`; unlock patch 0006 in `0.9.7-2.5`; size patch 0007
  in `0.9.7-2.6`), provides and conflicts with `hyprlock`, retains Arch dependencies and generated soname
  dependencies, names the PAM backup `etc/pam.d/hyprlock` explicitly and installs the upstream BSD-3-Clause license under
  `/usr/share/licenses/hyprlock-mirroros/LICENSE`. No MirrorOS license headers are added to the derivation or patches.
- `0001-pam-defer-start-until-input.patch`: defer PAM until submitted input when native fingerprint is enabled,
  avoiding fingerprint unlock failures in [#1074](https://github.com/hyprwm/hyprlock/issues/1074) and
  [#1100](https://github.com/hyprwm/hyprlock/issues/1100). Deliberate divergence from eager startup in
  [#1003](https://github.com/hyprwm/hyprlock/pull/1003), not an upstream contribution candidate.
- `0002-fprint-release-on-match.patch`: release the reader on a match for quick relocking.
- `0003-fprint-retry-claim-when-in-use.patch`: retry `AlreadyInUse` for about 35 seconds, backing off from 250 ms
  to 2 seconds, except while fading out or terminating.
- `0004-fprint-clear-prompt-when-disabled.patch`: clear the prompt on exhaustion, unknown errors, disconnect and
  failed verification restart.
- `0005-fprint-ignore-unowned-verification-signals.patch`: DEC-007 amendment after the T14s contention finding:
  upstream `0.9.7` accepted another client's authentic fprintd match despite a failed Claim. Track claim ownership
  and own verification, ignore unowned status/presentation signals, and invalidate stale asynchronous replies.
  Evidence: ignored `evidence/lock/lab-02-39/t14s/step-6-pending-*.log`; the original Fingerprint.cpp/.hpp match
  the verified source archive above. Patches 0002–0005 are upstream contribution follow-ups, not merged fixes.
- `0006-unlock-without-frame-when-animations-disabled.patch`: with `animations:enabled = false`, unlock at once instead
  of waiting for a drawn frame. Upstream `0.9.7` ends its fade out only when a frame is drawn, and none is while the
  outputs are off, so an accepted fingerprint left the session locked until the next key or pointer input, which then
  unlocked it ([#823](https://github.com/hyprwm/hyprlock/issues/823), open on 2026-12-30). Seen on the T14s and the
  Framework 13 Pro on 2026-12-30. It depends on the `animations` block of `hyprlock.conf`. Contract:
  `tests/capabilities/desktop/lock/unlock-without-frame.bats`, with the same source archive as the provider-state tests.
- `0007-logical-sizes-per-output.patch`: add the option `general:logical_sizes`, off by default. When it is on, the size,
  position, outline, rounding and font size of input fields and labels are multiplied by the scale of their output, and
  `$SCALE` in a label is that scale in percent. Percentage sizes stay relative to the output. Upstream `0.9.7` uses
  physical pixels, so one configuration cannot fit outputs with different scales. The text resource ID also includes the
  whole font size, because the same text at two close sizes could share one texture. It does not touch authentication.
  Contract: `tests/capabilities/desktop/lock/logical-sizes.bats`, with the same source archive.
- Contention policy: no fingerprint line while Claim is busy; password remains available. Retry may restore the
  line only after claiming the reader and starting an own verification. This does not prevent a touch authorizing
  a hidden polkit/sudo request (RISK-002); corrected-candidate acceptance remains gated on attended tests.
  Global locker exclusivity was considered but not adopted: the
  [fprintd API](https://fprint.freedesktop.org/fprintd-dev/Device.html) and
  [v1.94.5 source](https://gitlab.freedesktop.org/libfprint/fprintd/-/blob/v1.94.5/src/device.c) bind Stop/Release
  to the claimant and provide no priority Claim. T14s read-only package inspection: `fprintd 1.94.5-2`,
  `libfprint 1.94.100-1`; no daemon changes or restarts were performed for this investigation.
- Provider-state tests: `HYPRLOCK_SOURCE_ARCHIVE=/path/to/hyprlock-0.9.7.tar.gz bats
  tests/capabilities/desktop/lock/fingerprint-state.bats` with g++ available. The test verifies the archive SHA-256,
  applies the seven patches with zero fuzz and compiles actual provider methods against isolated test-only D-Bus
  doubles. It treats signals as authentic fprintd broadcasts, not sender spoofing. No test downloads or privilege
  changes; missing source/compiler is a skip, which is not sufficient for adoption.
- [build-hyprlock](build-hyprlock) stages the reviewed recipe and patches in the selected user's cache and runs
  `makepkg` without `-s`. Configure uses `cfg_local_package_replace`: build first, refuse a modified packaged PAM
  file, remove official hyprlock, install the local artifact and attempt official-package recovery on failure.
  An installation uses the package compiled by the ISO build instead when it matches
  ([ADR 0053](../../../docs/adr/0053-prebuilt-local-packages-in-the-iso.md)), including the exact versions of
  Hyprgraphics, Hyprlang, Hyprutils and sdbus-c++.
  The official-package check requires the exact returned package name: reference-VM pacman
  `7.1.0.r9.g54d9411-3` resolves `pacman -Q hyprlock` to installed `hyprlock-mirroros` through `provides`.
  Checking only query success incorrectly attempts to remove the absent official package during local upgrades.
  The failed 2.2 configure log is retained under ignored
  `evidence/lock/lab-02-39/patch-0005/vm/configure-failure.log`; the mechanism contract reproduces this resolution.
- Maintenance registers `hyprlock-mirroros` as a local recipe under [ADR 0039](../../../docs/adr/0039-installed-system-maintenance-boundary.md).
  On the Story 4.7 P7 lab overlay, the installed `hyprlock-mirroros 0.9.7-2.2` required `libhyprgraphics.so=6-64`;
  pacman rejected a full upgrade proposing Arch `hyprgraphics 0.8.0-1` (from `0.7.0-1`) before installing any
  packages. Maintenance must report an unresolved soname dependency before apply. A rebuild against the new
  ABI and its delivery are separate verification steps; the normal post-upgrade configure rebuild cannot unblock
  a transaction that pacman already rejects.
- Release `0.9.7-2.3` takes the [upstream namespace correction](https://github.com/hyprwm/hyprlock/commit/1c8367b01bb416146f863a5841c8d35229968581)
  from the [Arch `0.9.7-5` recipe](https://gitlab.archlinux.org/archlinux/packaging/packages/hyprlock/-/blob/0.9.7-5/PKGBUILD),
  pins the original patch at SHA-256 `b022346a92833e914991fed659651ba8b4314bbbad0440de3ea27caa7a3fbefd`, and
  excludes `flake.lock` as Arch does. The correction removes the namespace collision exposed by Hyprgraphics
  `0.8.0` without altering the five authentication patches. In a verified Arch container, the prototype
  compiled with `hyprgraphics 0.8.0-1` and required `libhyprgraphics.so=7-64` (`libhyprgraphics.so.7` in the ELF).
  Installed lock/unlock qualification and coordinated maintenance delivery are not established by that build.
- Release `0.9.7-2.4` rebuilds `0.9.7-2.3` for `libhyprgraphics.so=8-64` (Arch `hyprgraphics 0.9.0-1`); only
  `pkgrel` changes. Built on 2026-12-29 without privileges in a disposable container from the Arch image
  `sha256:bd371c09f3bdac91bf47ce7dc375fd5fb4e58e6805dc00f535412ad15ae09d9b`, with `hyprutils 0.14.5-1`,
  `hyprlang 0.6.8-5` and `sdbus-cpp 2.4.0-1`. The archive SHA-256 is
  `6a1188bd8c23cc17a042989a7141d563afafc5d0bfd73282ebc93f05286de5ca`; its file list, modes and PAM file match
  `0.9.7-2.3`. Arch already ships hyprlock `0.9.8`; moving to it needs a separate review of the patches.
  Password and fingerprint unlock passed with this archive on the T14s and the Framework 13 Pro, and again after
  maintenance rebuilt the package from the same recipe and the graphical session restarted.
- Release `0.9.7-2.5` adds patch 0006. Built on the T14s on 2026-12-30 without privileges, with `hyprgraphics 0.9.0-1`,
  `hyprutils 0.14.5-1`, `hyprlang 0.6.8-5` and `sdbus-cpp 2.4.0-1`; its file list and PAM file match `0.9.7-2.4`.
- Release `0.9.7-2.6` adds patch 0007. Built on the T14s on 2026-12-30 without privileges, with the same library versions
  as `0.9.7-2.5`; its file list, modes and PAM file match that release. The binary was tried on the Framework 13 Pro
  without installing it, with outputs at scales 2.13 and 1.25, and the maintainer reported that the size looks right.
  Installed on both laptops on 2026-12-31: password and fingerprint unlock passed, also with the screen off, and the
  size is right on the T14s with outputs at scales 1.33 and 1.25.
- `desktop/lock` relies on [system/fingerprint](../../system/fingerprint/sources.md) for `fprintd` and `libfprint`;
  that step precedes it in [configure-steps](../../configure-steps). Configure provides `cmake`,
  `hyprwayland-scanner`, and `patchutils` for the build and `pango` as a runtime dependency, alongside hypridle.
  The Arch `0.9.7-5` recipe declares `patchutils` and `pango`; the verified Arch build used `patchutils 0.4.5-1`
  and `pango 1:1.59.0-1`.
- Arch updates do not automatically replace this package. Follow the
  [manual recipe update procedure](../../../docs/procedures/hardware.md#fingerprint): update version and source
  checksum, review each patch and rerun the package, configuration and hardware gates.

## Ownership and lifecycle (DEC-023)

| Item | Location | Owner |
|---|---|---|
| Idle and lock requests | `~/.config/hypr/hypridle.conf` | Managed user file (`hypridle.conf`) |
| Lock surface | `~/.config/hypr/hyprlock.conf` | Managed user file (`hyprlock.conf`) |
| Lock colors | `~/.local/state/mirroros/current/theme/hyprlock.conf` | Selected theme ([theme sources](../../visual/theme/sources.md)) |
| Fingerprint prompt renderer | `/usr/share/mirroros/lock/fingerprint-prompt` | MirrorOS, system file, root:root 0755 |
| Idle suspend condition | `/usr/share/mirroros/lock/idle-suspend-allowed` | MirrorOS, system file, root:root 0755 |
| Service | packaged `/usr/lib/systemd/user/hypridle.service` | Package |
| MirrorOS addition | `/etc/systemd/user/hypridle.service.d/10-mirroros.conf` | MirrorOS, tracked delivery |
| Enablement | `~/.config/systemd/user/graphical-session.target.wants/hypridle.service` | Selected user only |

Both native files use hypridle's and hyprlock's default paths, so no environment variable or argument is needed.
Unmarked files and links stay user-owned. The drop-in only removes a stale while-away lock marker before hypridle
starts, asks a running shell to reread it, and runs the service in `session.slice`, so `systemd-oomd` never closes the
lock screen ([ADR 0057](../../../docs/adr/0057-memory-policy-by-installed-ram.md)); the packaged command, restart policy and dependencies are unchanged.
hyprlock runs as a child of hypridle's `lock_cmd`, never of the shell, so stopping or restarting the shell leaves the
lock in place. Configure never starts, restarts or reloads hypridle.

## Configuration choices

- Lock after 300 seconds idle and before sleep; every lock path reaches `lock_cmd`.
- `lock_cmd` runs `/usr/share/mirroros/lock/lock-screen` only when no hyprlock exists. It selects layout index 0
  before starting hyprlock (decision J(a)) and, once hyprlock exits after unlocking, restores the layout that was
  active before locking (plan 02-20). A layout that cannot be read or switched never prevents locking.
  Behavior reference only: Omarchy `bin/omarchy-system-lock` at `7075b61c6aaa5d8589f6e816867508fc96dc49d9` (MIT)
  also selects the first layout when locking; no Omarchy file or script is copied or executed. Since plan 02-20
  index 0 is the configured layout ([ADR 0015](../../../docs/adr/0015-greeter-keyboard-layout-switching.md)), and
  `SUPER+I` / `SUPER+SHIFT+I` do not work at the lock screen. In the plan 02-20 VM (packaged hyprlock), hyprlock
  follows only the first layout change after locking; later changes switch the compositor layout but not the lock
  screen's indicator. Keeping the active layout when locking and switching while locked were therefore rejected,
  so the lock always uses the configured layout. Known cosmetic limitation: when another layout is active, the
  shell bar briefly shows the configured layout before the lock surface covers it.
- `hyprlock.conf` sets `general:logical_sizes = true` (patch 0007), so the 378x57 field, its border of 3 and the
  fingerprint line are logical sizes that follow the scale of each output (DEC-012 of the greeter and lock interview
  log). Until `0.9.7-2.5`, `lock-screen` wrote physical sizes for the focused output to
  `~/.cache/mirroros/lock/geometry.conf`, which were wrong on an output with another scale. Nothing reads that file now,
  and configure does not remove an existing one.
- With Ferris mode active ([ADR 0033](../../../docs/adr/0033-session-bound-keyboard-remapping-with-kanata.md)),
  `lock-screen` runs `/usr/share/mirroros/keyboard/keyboard-mode lock-stop` before reading and switching the layout,
  which stops the session's Kanata instance without waiting, so hyprlock receives native input in the configured
  layout. After hyprlock exits and the previous layout is restored, `keyboard-mode lock-restore` starts the instance
  again only if `lock-stop` stopped it. Neither call changes the remembered Ferris preference, and a missing or
  failed `keyboard-mode` never prevents locking. Plan 02-44 prototype on the T14s: the stop added 58-69 ms before
  hyprlock and Kanata was inactive before hyprlock locked in 5/5 runs; Kanata takes about 2.6 s to grab the
  keyboard again after unlocking, during which input is native.
- `on_lock_cmd` / `on_unlock_cmd` maintain `$XDG_RUNTIME_DIR/mirroros-shell-locked` and call the shell's
  `notifications lockChanged` IPC function for the while-away count (DEC-021/022; gate passed in plan 02-19
  Task 1). The marker carries no notification content.
- The screen turns off after 330 seconds idle, or after 30 seconds idle while the session is locked, also with the
  charger connected (DEC-007 of the
  [sleep and idle interview log](../../../docs/technical-interviews/sleep-and-idle-policy_log.md)). The locked rule
  reads the marker above, has no retry and ignores idle inhibitors (amendment of 2026-12-30), so a locked screen also
  turns off with Stay Awake on. Activity, resume and unlock turn the screen on; unlock does it because a
  fingerprint does not count as activity. For the same reason unlock runs `hl.dsp.force_idle(0)`, which in Hyprland
  `v0.57.2` (`src/protocols/IdleNotify.cpp`) restarts every idle count like real input and still obeys inhibitors.
  Without it, a fingerprint unlock at 5:18 on the Framework 13 Pro (2026-12-30) was followed by the 330 second screen
  off, and the idle lock would not have run again before the next input. The dispatcher
  syntax is the one in the example configuration packaged with
  `hypridle 0.1.8-2` (`/usr/share/hypr/hypridle.conf`), read on the T14s on 2026-12-30.
- Keyboard and pointer input also turn the screen on through Hyprland (`misc:key_press_enables_dpms` and
  `misc:mouse_move_enables_dpms` in the compositor `defaults.lua`). hypridle `0.1.8` recreates its rules when its last
  logind or D-Bus inhibitor ends while idle (`onInhibit` in `src/core/Hypridle.cpp`), which loses a pending
  `on-resume`. On 2027-01-02, when the shell was killed with Stay Awake on, the session locked and the screen off, the
  screen stayed off during input until the unlock.
- After 900 seconds idle, hypridle runs `systemctl suspend` if `idle-suspend-allowed` succeeds, and checks again every
  60 seconds while the session stays idle (DEC-006). The condition needs a system battery that reports `Discharging`
  and no open remote logind session; a peripheral battery (`scope` `Device`) and a session in the `closing` state do
  not count, and a failed query means "do not suspend". hypridle `0.1.8` runs the condition in its event loop, so each
  logind query is limited to 2 seconds.
- The same condition refuses while the battery drains to its charge limit with the charger connected: the kernel end
  threshold is below 100, a Mains supply is online and the level is above the threshold
  ([ADR 0059](../../../docs/adr/0059-battery-charge-limit-through-upower.md)). A threshold, level or charger that cannot be
  read also refuses. Without the charger, or on a battery without thresholds, nothing changes.
- Without an active limit it refuses above 98% with the charger connected. On 2027-01-02 the Framework reported `Discharging`
  on the charger in two samples 30 seconds apart when the battery became full, and in one after plugging it back in.
- Read in hypridle `v0.1.8` `src/core/Hypridle.cpp`: inhibitors are checked when a step first fires, but not on the
  condition retries, so an application that asks to stay awake while a retry is pending may not prevent the suspend
  (RISK-004). Activity cancels every pending retry.
- No screensaver or backlight policy.
- `hyprlock.conf` is an original MirrorOS layout under
  [ADR 0021](../../../docs/adr/0021-neutral-greeter-and-themed-lock.md): one password field over the selected
  background (`~/.local/state/mirroros/current/background`, ADR 0020), amended by ADR 0031 for one fingerprint
  line below the field, with `blur_passes = 3`, `blur_size = 8` and
  `brightness = 0.9`, or the theme background color when the image is missing; no clock, keyboard layout,
  screenshot, window or notification content. The field has an accent border, no rounding, the theme
  background at 80% and an `Enter Password` placeholder at 60% opacity. A failure shows
  `<i>$PAMFAIL$FPRINTFAIL</i>` (including faillock's remaining time and fingerprint errors) for five seconds (`general:fail_timeout = 5000`); the faillock policy is unchanged.
- Native fingerprint is statically enabled on every target, without a reader probe. The ready message is
  `Use your fingerprint or password`; the present message is `Reading fingerprint…`. The prompt renderer prints
  nothing for an empty `$FPRINTPROMPT` and otherwise prints the UTF-8 U+F0237 glyph, two spaces and the prompt.
  It uses Bash builtins only, with no D-Bus query or child process, and receives no credentials. Its optional second
  argument is the scale of the output in percent (`$SCALE`, patch 0007; 100 when missing or invalid), from which it
  computes an absolute Pango size for the glyph: hyprgraphics `0.6.0` resets
  relative sizes with `pango_attr_scale_new(1)`. Text is 14 logical points, the glyph 18 logical points (1024 Pango
  units per physical point), and the centered line is offset by -62.5 logical pixels (-100 physical at scale 1.6).
  The label uses the theme foreground. Empty prompts after reader absence, no prints or disabled verification hide
  the line; a busy reader also leaves the line empty, with status and presentation from other clients ignored.
  VM and hardware gates must confirm those cases on the amended candidate. No suspend/resume mitigation ships.
- Colors are the variables `$background`, `$field`, `$foreground`, `$accent` and `$failure`. The managed file
  defines neutral literal fallbacks (the greeter's colors), then sources the selected theme's `hyprlock.conf`
  through the `current/theme` link, as Foot does. A missing theme file is logged by hyprlock and the fallbacks
  remain. The link is user-controlled and hyprlock configuration can run commands through labels, so the lock
  trusts the selected theme like the user-writable lock file itself. Both paths use the default XDG state directory
  (`~/.local/state`), not a custom `XDG_STATE_HOME`.
- The previously shipped layout carried the managed header, so configure replaces it; a personal (unmarked) or
  linked `hyprlock.conf` stays user-owned and keeps its own layout.
- Behavior reference only: Omarchy `4.0.6-1` (inspected read-only on the reference VM) locks with one field over a
  blurred background; no Omarchy file, value set or asset is copied.

## Open limits

- The packaged unit's exact contents are verified on an installed system (plan 02-19 Task 3), not assumed here.
- If hypridle itself fails while locked, its service stop also ends the hyprlock child (default kill mode);
  Hyprland then shows its lockdead screen. Recovery (`misc:allow_session_lock_restore`) is untested.
- The idle steps passed attended checks on the T14s and the Framework 13 Pro on 2026-12-30, most of them with shorter
  times ([record](../../../docs/procedures/hardware.md#sleep-and-idle-policy-validation)). After sleep,
  `hl.dsp.force_idle(0)` restarts the idle count and both suspended again, but they were woken with the power button,
  which counts as activity; a wake without any input is untested. From the hypridle source,
  an inhibitor released while the screen is off recreates the idle notifications, so the next activity may not turn the
  screen on until the session is unlocked.
- Multi-output lock, idle inhibition by applications and lock after resume remain unqualified. From the
  hyprlock `0.9.7` source, a scale change while locked recreates the field and the fingerprint line of that output at the
  new scale; this is untested. The background `blur_size` stays in physical pixels.
- The ADR 0021 behavior (theme sourcing through `~` and the link, missing theme file, missing background, blur,
  percentage sizes and the failure display) was first observed with temporary configurations on hyprlock `0.9.6`;
  the file delivered then and its focused-output geometry, since replaced by patch 0007, are VM-qualified on the
  existing reference installation
  ([record](../../../docs/procedures/greeter-plymouth.md#adr-0021-greeter-and-lock)), not on a clean installation
  or physical hardware.
