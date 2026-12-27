# Per-target configure settings: consolidated plan

## Purpose

MirrorOS applies machine-specific settings through `operations/configure`, so that both new installations and already
installed systems receive them [DEC-001]. The mechanism is small but reusable: it serves several settings per target
instead of a single hibernation fix [DEC-002].

## Scope

The first settings are `pm_async=0` for the Framework Laptop 13 Pro and per-target display settings. `pm_async=0` is a
workaround for a driver fault, supported by 30 of 30 kernel test cycles and only three real hibernations, so it must be
removable once the kernel is fixed. The Framework identity also matches other Laptop 13 machines with Ryzen AI 300
[DEC-003].

The T14s `HibernateMode=shutdown` setting moves from the installer to the same mechanism. This changes part of ADR 0023
and touches the installation plan, engine, postconditions, contracts and tests [DEC-004]. All of this belongs to one
plan [DEC-005].

## Mechanism

Each target may declare values in `targets/<id>/configure.json`. `configure` recognizes the machine by the exact identity
in `target.json`; an unknown key is an error and an unrecognized machine keeps the normal defaults [DEC-007]. The
installed revision and maintenance deliveries must include `targets/` [DEC-011]. When a target stops declaring a
setting, `configure` removes the file it delivered, unless it was edited locally; then it reports the conflict and stops
[DEC-008].

`pm_async` uses a one-line `tmpfiles.d` file instead of a service, and `configure` applies it at once on a running
system [DEC-006]. For the T14s, `hibernate_mode` leaves the installation plan (format 6 to 7) and `configure` adopts the
existing drop-in. It is delivered even when hibernation is disabled, where it has no effect; this changes ADR 0023
[DEC-010].

## Display

Screen rules live in the common `monitors.lua` and match the start of the screen description, so they follow the screen
on any machine or connector. All use the native resolution: 2.133 for the Framework Laptop 13 Pro panel, 1.333 for the
T14s panel and 1.25 for the MSI MAG342CQR, matched without its serial number. The virtual machine keeps its rule and
other screens stay at 1. The shortcut and the display panel gain the 1.333 and 2.133 steps. Personal rules still win
[DEC-009].

The common rules place the MSI at `0x0`, the T14s panel at `2752x342` and the Framework panel at `2752x252`, so that the
laptop sits to the right of the MSI with the bottom edges aligned [DEC-017]. `display` keeps mode, scale and position when
it enables a screen, and keeps that alignment when a scale changes. A configuration reload restores the defaults
[DEC-016, DEC-017].

On every machine foot uses size 11 and the interface font is `Adwaita Sans 9`, which matches the 12 px base of the
shell. Chrome page zoom stays at 100% [DEC-014].

## Delivery

An ADR is approved before any code [DEC-012]. The installed maintenance code carries only the directories it already
knows, so the work reaches existing machines in two updates. Update 1 brings the display settings, the text sizes and
maintenance support for `targets/`. Update 2 brings the per-target mechanism with `pm_async` and the T14s migration. If
`configure` finds no `targets/`, it reports it and continues, without applying or removing per-target settings
[DEC-015].

`dosfstools` is a separate change, and no manual file is added to the Framework meanwhile; after a reboot it uses
suspend only until update 2 [DEC-013].

## Findings from the repository

- The live ISO embeds `targets/`, but the installed revision and maintenance updates (`deliveryPaths` in
  `operations/lib/maintenance/revision.mjs`) do not carry it.
- The greeter loads the same `monitors.lua` as the session. The personal monitor file loads later and still wins.
- `configure` has no shared helper that removes a file it delivered earlier.

## Follow-ups

Correct the timing sentence in `docs/procedures/hardware.md` [TODO-001] and repair the Framework ESP from the live ISO
[TODO-002].
