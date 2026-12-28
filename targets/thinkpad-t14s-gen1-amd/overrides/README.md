# Overrides

Explicit target-machine overrides for `thinkpad-t14s-gen1-amd` belong here. Discovery reads
`discovery.json` and accepts only the allowlisted policy keys of `install/discovery/policy.json`.
An unknown key, or any attempt to override a detected fact, is invalid input. No discovery override is
defined for this profile.

An optional `plan.json` accepts only `hostname`; none is defined. Plan overrides apply only after a verified profile
match. The hibernate mode is a configure setting in [`configure.json`](../configure.json), not an override.

See [ADR 0055](../../../docs/adr/0055-per-target-configure-settings.md) and
[`contracts/installation-plan.md`](../../../contracts/installation-plan.md).
