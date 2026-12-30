# ADR 0058: Sleep Record Hook

## Identifier and title

- **Identifier:** `0058`
- **Title:** Sleep Record Hook

## Status

`Accepted`

The maintainer accepted this decision on 2026-12-30 at the plan 01-10 ADR checkpoint. Implementation and validation
remain with that plan.

## Date

`2026-12-30`

## Context and question

MirrorOS has no reliable data on how much battery each laptop uses while it sleeps. The Story 4.9 battery panel also
plans sleep statistics, so the data needs fixed fields that a program can read.

A complete record needs one reading immediately before sleep and another after it. The code that takes them must run even
when the session is already locked, or when nobody is logged in. Story 4.9 requires an ADR for a privilege beyond the
accepted ones.

Which component records each suspend, with which privilege and limits?

## Constraints and decision criteria

- The first reading must not be lost, including in an idle suspend after the automatic lock.
- A failure of the record must never prevent or noticeably delay sleep or resume.
- The record must be readable without root and contain no personal data.
- No new resident service.

## Alternatives considered

- **User script started by hypridle.** Needs no root. Discarded because hypridle no longer delays sleep once the session
  is locked, and systemd freezes `user.slice` during sleep, so the first reading could be lost in the main case.
- **Resident service with an inhibitor lock.** This is the mechanism that systemd recommends. Discarded because it needs
  a process that is always running to do a few milliseconds of work per suspend.
- **One text line in the journal.** Discarded because the battery panel needs fixed fields.
- **No record.** Discarded because the sleep drain would stay unknown.

## Evidence

- **Decision record:** DEC-008 and RISK-005 of the
  [interview log](../technical-interviews/sleep-and-idle-policy_log.md).
- **`systemd-suspend.service(8)`, systemd 263-1, read on the T14s on 2026-12-30:** systemd runs every executable in
  `/usr/lib/systemd/system-sleep/` before and after sleep, and waits for all of them to finish. `SYSTEMD_SLEEP_ACTION`
  gives the phase of suspend-then-hibernate. `user.slice` is frozen while they run.
- **Warning in the same page:** these executables "are intended for local use only and should be considered hacks", and
  applications should use inhibitor locks instead.
- **Prior art:** [Omarchy](https://github.com/omacom/omarchy) (`MIT`), read at `004bdadef`, records sleep drain with the
  hook `default/systemd/system-sleep/omarchy-sleep-stats`.
- **Not available yet:** the MirrorOS hook has not been written or run on either laptop.

## Decision

Configure installs one hook in `/usr/lib/systemd/system-sleep/`. It runs as root, only when systemd enters or leaves
sleep, within these limits:

- **Reads:** only system data about power, sleep and wake-ups, from `/sys`, `/proc` and the variables that systemd sets.
  It reads nothing from home directories or user sessions.
- **Writes:** one persistent file, `/var/lib/mirroros/sleep-history.tsv`, replaced atomically with mode `0644` and
  limited to the last 200 entries. The reading taken before sleep waits in a temporary file under `/run`. It changes no
  system setting.
- **Content:** Omarchy's fields, the phase, the battery energy before and after without rounding, and the wake
  interrupt. It includes no user names, application names or network data.
- **Network:** none.
- **Time:** each run stops after at most 5 seconds.
- **Failure:** the hook always exits successfully. After an error, a timeout or missing data, sleep continues and the
  entry can be incomplete or absent.

MirrorOS accepts the systemd warning for this hook only, because the record is local, optional and does not take part in
the sleep decision. This ADR does not authorize other sleep hooks.

Showing the data belongs to the battery panel plan.

## Consequences and trade-offs

- Sleep drain can be compared between laptops, kernels and settings.
- MirrorOS gains code that runs as root on every suspend, so changes to it need careful review.
- In the worst case the hook adds 5 seconds before sleep and another 5 after it.
- The file shows when the laptop slept to every local user.
- The wake interrupt does not always identify the cause: the lid, the charger and the power button can share one.
- Battery use has no meaning when a charger was connected, so it is left empty.
- systemd can change or remove this mechanism, because it does not recommend it for applications.

## Replacement or reversal boundary

Removing the hook and its file reverses the decision, with no effect on sleep. Withdraw it if it delays or disturbs
sleep on either laptop, or if systemd drops the mechanism.

A resident service, another persistent file, network access, personal data or any influence on the sleep decision
requires a new ADR.

## Required validation

- Obtain explicit acceptance before implementing the hook.
- Test the fields, the 200-entry limit, batteries that report energy or charge, a connected charger, missing data,
  errors and the timeout.
- On both laptops, confirm that a suspend adds one entry and that sleep and resume work normally.

## References

- [Interview log](../technical-interviews/sleep-and-idle-policy_log.md) (DEC-008) and
  [consolidated plan](../technical-interviews/sleep-and-idle-policy_plan.md)
- [Story 4.9](../epics.md#story-49-close-daily-use-gaps)
- [Hardware procedure](../procedures/hardware.md)
- [Omarchy](https://github.com/omacom/omarchy)

## Superseded by

`None`
