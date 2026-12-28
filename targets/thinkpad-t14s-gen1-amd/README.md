# thinkpad-t14s-gen1-amd

Recognized, unqualified profile for the maintainer's ThinkPad T14s Gen 1 AMD. It is not an NFR27 target,
adds no MVP or `target-laptop-eligible` gate, and makes no compatibility or support promise. The Framework
Laptop 13 Pro remains the sole laptop in the MVP qualification boundary. See
[ADR 0023](../../docs/adr/0023-recognized-unqualified-targets-and-target-hibernate-mode.md).

- `target.json` declares `identity.status: defined`, `virtualization: none`, and the exact DMI identity
  `sys_vendor: LENOVO`, `product_name: 20UJ001RMX`. These values were captured during the exploratory
  MirrorOS installation on 2026-10-27 (local finding `TODO-582784b9`). The evidence is non-qualifying;
  no serial numbers or UUIDs are recorded.
- Exact `product_name` matching deliberately excludes other SKUs. `product_version` is not used because
  `ThinkPad T14s Gen 1` is shared with the Intel variant. No family or MTM-prefix matching is performed.
- `configure.json` declares `hibernate_mode: shutdown`. Configure delivers it to every machine that matches this
  identity, also when hibernation is disabled, where it has no effect
  ([ADR 0055](../../docs/adr/0055-per-target-configure-settings.md)).
- `overrides/` holds explicit, reviewable target overrides; none is defined. See
  [the override notes](overrides/README.md).

Known exploratory findings in `TODO-582784b9`:

- Hibernation in the default `platform` mode aborts during firmware S4 entry. The local `shutdown`
  workaround permits resume; product delivery and attended verification are tracked by plan 02-24. On 2026-12-28
  configure took over the installed drop-in and one attended hibernation resumed in the same boot (revision `9100bd7`).
- `mt7921e` reports restore error `-110` with delayed Wi-Fi recovery. This finding remains open. Story 4.4
  acceptance (2026-11-05/06) saw the error persist after session-menu hibernate while Wi-Fi reconnected;
  recovery latency was not measured. On 2026-12-28 the error appeared again and Wi-Fi authenticated about 6 s after
  resume (one hibernation). Disabling `wifi.powersave` reduced exploratory idle RTT from about 21 to
  5 ms but did not remove the error (2026-11-03); TODO-005 is deferred.
- The firmware reports battery charge thresholds of 95 and 100 with automatic charge behavior. Their origin is
  unknown, nothing in this repository sets them, and the maintainer left them unchanged.
- Fingerprint-session behaviour was observed on Omarchy; that exploratory finding remains open. On every target,
  `system/fingerprint` supplies `fprintd` for polkit and sudo
  ([ADR 0030](../../docs/adr/0030-shell-hosted-polkit-agent-and-fingerprint.md)); the screen lock uses patched
  hyprlock's native fingerprint client ([ADR 0031](../../docs/adr/0031-patched-hyprlock-native-fingerprint.md)).
  This profile adds no fingerprint mitigation. Plan 02-39 validated the attended lock on `hyprlock-mirroros
  0.9.7-2.2` (`fdbcdb4`, 2026-11-16), including contention isolation and password fallback; RISK-002 was explicitly
  accepted. No-prints/re-enrollment and five suspend/resume cycles are carried forward from `2.1` by maintainer
  decision, not revalidated on `2.2`. These are non-qualifying results; the
  [hardware validation matrix](../../docs/procedures/hardware.md#validation-matrix) records evidence hashes and limits.

Story 4.4 provider exploration was approved on 2026-11-03. The
[hardware procedure](../../docs/procedures/hardware.md) owns the per-capability validation matrix, terminal
connectivity fallback, private VPN workflow, diagnostics and rollback. Clean reference-VM and delivered T14s
daily-use acceptance finished in plan 02-25 as non-qualifying evidence; the matrix records each result with its
date and commit.
The approved tuning is the user A2DP reconnect preference only. Wi-Fi power-save delivery (TODO-005) is deferred;
no target override, global USB autosuspend change or keyboard-backlight hook is added here. The acceptance
findings above do not resolve the existing Wi-Fi or fingerprint findings.

Every target also has to satisfy the common boundary enforced by discovery: `x86_64`, 64-bit UEFI, and at
least one eligible non-removable disk that is not the live medium. Recognition grants no installation
authorization and is not qualification.

See [`contracts/target-facts.md`](../../contracts/target-facts.md) for the discovery format and validation
rules.
