# framework-13-pro-amd

Target definition for the physical target: Framework Laptop 13 Pro with an AMD Ryzen AI 300 series
processor and integrated AMD graphics only. See
[ADR 0005](../../docs/adr/0005-physical-target-change.md).

- `target.json` declares `identity.status: defined`, `virtualization: none`, and the exact DMI identity
  `sys_vendor: Framework`, `product_name: Laptop 13 (AMD Ryzen AI 300 Series)`. Both values were captured
  read-only on the machine on 2026-12-23, from a live MirrorOS medium built from commit `ee07c83`. Serial
  numbers and UUIDs are never recorded.
- The firmware does not report "Pro". Any Framework Laptop 13 that reports the same two values also matches
  this profile. The maintainer accepted this limit on 2026-12-23.
- The capture confirms integrated AMD graphics only (Radeon 890M, `1002:150e`), as ADR 0005 states. It is
  identity and topology evidence, not physical qualification.
- `configure.json` declares `hibernation: "disabled"`, because hibernation is unreliable and can lose the session.
  Configure delivers the block to every machine that matches this identity
  ([ADR 0055](../../docs/adr/0055-per-target-configure-settings.md)): use suspend only. The [hibernation finding](../../docs/procedures/hardware.md#framework-hibernation-finding) records the
  results and the check required to withdraw the setting.
- `configure.json` declares `charge_control: "standard"`, so that the kernel exposes the standard charge thresholds from the
  next boot ([ADR 0059](../../docs/adr/0059-battery-charge-limit-through-upower.md)). They work only after the
  [BIOS steps](../../docs/procedures/hardware.md#framework-charge-limit), on every machine that matches this identity.
- `overrides/` holds explicit, reviewable target overrides. It is empty in Story 2.2.

Every target also has to satisfy the common boundary enforced by discovery: `x86_64`, 64-bit UEFI, and at
least one eligible non-removable disk that is not the live medium.

See [`contracts/target-facts.md`](../../contracts/target-facts.md) for the discovery format and validation
rules.
