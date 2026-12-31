# Sleep and idle policy: decision log

Append-only. Persistence activated by the maintainer on 2026-12-29.

## DEC-001
- **Question**: What is the general sleep and idle scheme for each laptop?
- **Context/Nuances**: Both laptops currently advertise only s2idle. The T14s can expose S3 through a BIOS setting, but
  s2idle works well there. Hibernation on the Framework fails intermittently and loses the session, also with
  `pm_async=0`; it stays blocked until the `amdgpu` fault is fixed. Today both laptops lock after 5 minutes, but the
  screen stays on and they never suspend when idle.
- **User Response**: "si, apruebo el esquema."
- **Decision**:
  - Both: keep s2idle. Lock after 5 minutes idle, turn the screen off 30 seconds later, and suspend after 15 minutes
    idle only on battery. With the charger connected, never suspend for inactivity. Stay Awake prevents all three idle
    steps. Lid, external monitor and power button behavior does not change.
  - Both: record the duration, deep-sleep share, battery use and wake source of each suspend.
  - Framework: block hibernation, so the menu no longer offers it; withdraw `pm_async=0`; power off at critical battery
    (2%). Keep the maintenance watch for the `amdgpu` fix.
  - T14s: keep `HibernateMode=shutdown`; hibernate at critical battery (2%). Test suspend-then-hibernate with a short
    delay and, only if it works, enable it with a 2-hour delay on battery.
  - Order: Framework protection, idle policy, suspend record, T14s suspend-then-hibernate.
  - Do not change ASPM, USB or NVMe power settings before there are measurements.
- **Status**: Accepted

## DEC-002
- **Question**: Is the work covered by one plan or two?
- **Context/Nuances**: The assistant recommended two plans: decided behavior first, then the suspend record and the T14s
  test, which depend on measurements. One plan gives a single review, but it cannot close until the T14s tests finish.
- **User Response**: "prefiero un solo plan"
- **Decision**: One plan covers the four parts of DEC-001.
- **Status**: Accepted

## TODO-001
- **Question**: How much battery does the Framework use during a full night suspended?
- **Context/Nuances**: The only usable sample is 88% to 87% in 2 hours (2026-12-24), with 1% resolution. Measure with the
  lid closed and without charger, HDMI or USB-A cards.
- **Status**: Pending

## RISK-001
- **Context/Nuances**: On battery, a long download or build stops after 15 minutes without input unless Stay Awake is on.
  The maintainer was told about this before approving DEC-001.
- **Status**: Accepted

## DEC-003
- **Question**: How is hibernation blocked on the Framework?
- **Context/Nuances**: Option A blocks it only in systemd and keeps the swapfile and `resume=`, so it is reverted by
  removing one setting. Option B also removes the swapfile and `resume=`; it frees disk space but changes the boot
  configuration and must be redone when the fix arrives. The block is temporary. Option A covers the menu,
  `systemctl hibernate` and UPower, but not root writing to `/sys/power`, which stays useful for testing a fixed kernel.
  The setting reaches every Framework 13 with the same firmware identity, as `pm_async` does today.
- **User Response**: "yes"
- **Decision**: Option A. Add the per-target key `hibernation`, whose only accepted value is `"disabled"`, and declare it
  in `targets/framework-13-pro-amd/configure.json`. It delivers a `sleep.conf.d` drop-in with `AllowHibernation=no`.
- **Status**: Accepted

## TODO-002
- **Question**: Does the block have the expected effect on the Framework?
- **Context/Nuances**: Check that the menu no longer allows hibernation and that UPower reports `PowerOff` as its critical
  action.
- **Status**: Pending

## DEC-004
- **Question**: When `pm_async=0` is withdrawn, is its support in the code removed too?
- **Context/Nuances**: The code that delivered `/etc/tmpfiles.d/60-mirroros-pm-async.conf` is also the code that removes
  it, so deleting it now would leave the file on the Framework. Option A removes only the declaration and leaves an
  unused key. Option B removes everything in two steps, with a second change after the Framework has updated. The key
  may be useful again when hibernation is tested with the fix. The kernel returns to its default (`1`) at the next boot,
  not when the update is applied.
- **User Response**: "yes"
- **Decision**: Option A. Remove `pm_async` from `targets/framework-13-pro-amd/configure.json`. Keep the key, its source
  file and its tests, and adapt the test that expects the value on the Framework. Update ADR 0055, the target README and
  `hardware.md`; the check for returning to hibernation withdraws the block instead of `pm_async`. If the fixed kernel
  works without the key, remove it then.
- **Status**: Accepted

## TODO-003
- **Question**: Does the Framework return to the kernel default and still suspend correctly?
- **Context/Nuances**: After a reboot, check that `/sys/power/pm_async` is `1` and run suspend cycles.
- **Status**: Pending

## DEC-005
- **Question**: How is the critical battery action set?
- **Context/Nuances**: Option A is one common setting; the Framework falls back to `PowerOff` because its hibernation is
  blocked, and returns to hibernating when the block is withdrawn. Option B sets one value per target: more explicit,
  but it adds another key that must also change when the block is withdrawn. Option A depends on the fallback that UPower
  documents. UPower has no configuration reload and configure has no helper that restarts services, so the setting takes
  effect at the next boot.
- **User Response**: "yes"
- **Decision**: Option A. Deliver a common drop-in in `/etc/UPower/UPower.conf.d/` with
  `CriticalPowerAction=Hibernate`. Keep the 2% threshold. It takes effect after a reboot. If the Framework does not fall
  back to `PowerOff`, use option B.
- **Status**: Accepted

## RISK-002
- **Context/Nuances**: UPower does not act while the laptop is suspended. If the Framework runs out of battery while
  suspended, it loses power suddenly and unsaved work is lost. Mitigation: power it off at night or in a bag until
  TODO-001 is measured. On the T14s, suspend-then-hibernate would cover this case.
- **Status**: Accepted

## TODO-004
- **Question**: Does UPower report the expected critical action after a reboot?
- **Context/Nuances**: Expected: `Hibernate` on the T14s and `PowerOff` on the Framework.
- **Status**: Pending

## DEC-006
- **Question**: Does an open SSH session prevent the idle suspend, and how is the suspend condition checked?
- **Context/Nuances**: The Framework is used remotely, so on battery it would suspend after 15 minutes with a remote task
  running, and Stay Awake can only be turned on from the desktop. macOS does something similar for active remote
  sessions. hypridle 0.1.8 supports a condition with retries for each step (`condition_cmd`, `condition_retry`), so no
  service of our own is needed. The retry also covers unplugging the charger after more than 15 minutes idle. The
  battery's own discharging state decides, because UPower can keep reporting the charger after it is unplugged
  (`6c5d7f7`). Closing the lid or choosing Suspend still suspends, and the screen still locks and turns off.
- **User Response**: "yes"
- **Decision**: After 15 minutes idle, hypridle suspends only if the battery is discharging and there are no remote
  sessions. If the condition is not met, it checks again every 60 seconds while the laptop stays idle.
- **Status**: Accepted

## RISK-003
- **Context/Nuances**: A forgotten SSH session keeps the laptop awake on battery.
- **Status**: Accepted

## TODO-005
- **Question**: Do the retries and inhibitors behave as expected?
- **Context/Nuances**: Check that using the laptop again cancels the retries, and that Stay Awake and application
  inhibitors still prevent the idle suspend.
- **Status**: Pending

## DEC-007
- **Question**: When does the screen turn off, also after a manual lock?
- **Context/Nuances**: With only the approved 5:30 rule, a manual lock would leave the screen on for 5 minutes and 30
  seconds. A second rule turns it off sooner when the user leaves, and also turns it off again after an accidental
  touch. Hyprland does not currently turn the screen on by itself on key or pointer input, so hypridle must do it. The
  fingerprint reader may not count as activity, which could leave an unlocked session with the screen off.
- **User Response**: "yes"
- **Decision**: Two rules on both laptops, also with the charger connected: turn the screen off after 5 minutes and 30
  seconds idle, and after 30 seconds idle if the session is already locked. Stay Awake prevents both, also after a
  manual lock. Turn the screen on with keyboard or pointer input, after resuming from suspend, and on unlock.
- **Amendment (2026-12-30)**: After testing both laptops, the maintainer decided that Stay Awake must not keep the
  screen of a locked session on. The 30-second rule now ignores idle inhibitors. Stay Awake still prevents the idle
  lock, the 5:30 rule and the idle suspend, also while the session is locked.
- **Status**: Accepted

## RISK-004
- **Context/Nuances**: hypridle 0.1.8 checks inhibitors when a step first fires, but not on its condition retries (read
  in `src/core/Hypridle.cpp`). An application that asks to stay awake while a retry is pending may not prevent the idle
  suspend. The case is rare.
- **Status**: Accepted

## TODO-006
- **Question**: Does the screen turn on in every case?
- **Context/Nuances**: Test keyboard, touchpad, fingerprint unlock and lid open, with and without an external monitor.
- **Status**: Pending

## DEC-008
- **Question**: How and where is each suspend recorded?
- **Context/Nuances**: The Story 4.9 battery panel group (`docs/epics.md`) plans sleep statistics, so the record needs
  fixed fields that the panel can read; one text line in the journal was discarded for that reason. The assistant then
  proposed a user script started by hypridle, with a file in the user's state directory. It was discarded after checking
  two facts: hypridle no longer delays sleep once the session is locked, and systemd freezes `user.slice` during sleep.
  The first reading could be lost in the main case, an idle suspend after the automatic lock. A systemd sleep hook runs
  as root, but systemd waits for it, tells it the phase of suspend-then-hibernate (`SYSTEMD_SLEEP_ACTION`), and it also
  works without a session. systemd describes these hooks as local hacks and recommends inhibitor locks, which would need
  a resident service. The maintainer asked whether the hook was rejected only because it needs an ADR; that alone is not
  a reason to reject it. Omarchy uses a hook too.
- **User Response**: "yes"
- **Decision**: Use a systemd sleep hook, after a short ADR that the maintainer accepts. It only reads system data and
  writes `/var/lib/mirroros/sleep-history.tsv`, readable without root, with the last 200 entries; it uses no network and
  no personal data. Fields: those of Omarchy, plus the phase, the battery energy before and after without rounding, and
  the wake interrupt. It has a short time limit, and an error or timeout never prevents sleep. This plan only collects
  the data; showing it belongs to the battery panel plan.
- **Status**: Accepted

## RISK-005
- **Context/Nuances**: The wake interrupt does not always identify the cause: the lid, the charger and the power button
  can share the ACPI interrupt. Battery use is not meaningful when a charger was connected.
- **Status**: Accepted

## TODO-007
- **Question**: Write the ADR for the sleep hook.
- **Context/Nuances**: It must record the limits of DEC-008 and be accepted before the hook is implemented. Story 4.9
  requires an ADR for a privilege beyond the accepted ones.
- **Status**: Pending

## TODO-008
- **Question**: Show the sleep statistics in the battery panel.
- **Context/Nuances**: Out of scope here; belongs to the Story 4.9 battery panel plan, which reads the DEC-008 file.
- **Status**: Pending

## DEC-009
- **Question**: How is suspend-then-hibernate enabled on the T14s only?
- **Context/Nuances**: The assistant first proposed a common `SleepOperation=suspend` and a new T14s key. The maintainer
  asked why systemd could not manage it all. That proposal only protected hypothetical machines. The systemd `sleep`
  action already chooses suspend-then-hibernate when it is allowed and suspend otherwise, and the Framework block
  (DEC-003) makes that choice correct on both laptops. The delay must be set: without it, a laptop with a battery
  hibernates only when the battery is low. systemd also hibernates before the delay if the battery falls below 5% during
  suspend. When the Framework block is withdrawn, it behaves like the T14s with no other change.
- **User Response**: "yes", after "que todo lo gestione systemd parece lo razonable"
- **Decision**: One common sleep drop-in with `HibernateDelaySec=2h` and `HibernateOnACPower=no`, and no new T14s key.
  The lid, the menu and the idle step use `sleep`. Before that, suspend-then-hibernate is tested on the T14s with a
  short temporary delay; until it passes, everything keeps using `suspend`, and if it fails it stays that way. The menu
  keeps the name "Suspend".
- **Status**: Accepted

## RISK-006
- **Context/Nuances**: A new laptop that can hibernate does so after 2 hours without having been tested. If it fails
  there, declare the same block as on the Framework.
- **Status**: Accepted

## TODO-009
- **Question**: Does `sleep` only suspend on the Framework?
- **Context/Nuances**: Check it with the hibernation block delivered.
- **Status**: Pending

## DEC-010
- **Question**: Is it acceptable that the T14s hibernates by itself while the disk is not encrypted?
- **Context/Nuances**: Hibernation copies all RAM to disk, including unlocked keyring secrets, browser sessions and the
  clipboard history. Until now that mostly happened when the user chose to hibernate; with DEC-009 it happens after every
  suspend longer than 2 hours on battery. The architecture already accepts an unencrypted root, but these secrets are
  normally only in memory. The alternative was to wait for encryption, which would keep the overnight battery use of
  suspend; encryption changes the architecture and probably needs a reinstallation.
- **User Response**: Option A. "Hay que ir pensando en incluir cifrado de disco (luks)".
- **Decision**: Accept it, and handle LUKS encryption as separate work, recorded in its own project todo. Update the
  texts that describe hibernation as user-initiated, starting with `capabilities/desktop/clipboard/sources.md` and
  `docs/procedures/clipboard.md`.
- **Status**: Accepted

## RISK-007
- **Context/Nuances**: Someone with physical access to the disk could read secrets from the hibernation image. The screen
  lock does not protect it. The Framework gets the same risk when its hibernation block is withdrawn.
- **Status**: Accepted

## DEC-011
- **Question**: What must the T14s pass before suspend-then-hibernate is enabled?
- **Context/Nuances**: Normal hibernation already passed 22 of 22 there; the untested part is waking up by itself to
  hibernate. The maintainer must be present, with work saved, because the laptop is powered on by hand after each
  hibernation.
- **User Response**: "yes"
- **Decision**: With a temporary 2-minute delay that disappears at reboot: five cycles on battery with the lid closed,
  which must hibernate and return to the locked session; one with the charger, which must not hibernate; and one opened
  before the delay, which must not hibernate afterwards. Then one real night with the 2-hour delay. Stop at the first
  failure and keep normal suspend. A Wi-Fi error that recovers by itself is already known there and is not a failure.
- **Status**: Accepted

## RISK-008
- **Context/Nuances**: A parallel interview (`memory-policy-by-ram`) has an open question: whether the swapfile stays
  active outside hibernation. If it is turned off and systemd then reports that the T14s cannot hibernate, `sleep` would
  only suspend, without a warning, and the critical battery action would power off. Repeat the availability check and the
  DEC-011 test after any such change.
- **Status**: Accepted

## Correction to DEC-010
- The clipboard texts do not describe hibernation as user-initiated. What must change there is the statement that there
  is no system-sleep hook, and they should add that hibernation can now be automatic.
- **Status**: Accepted

## DEC-012
- **Question**: Is the swapfile active only while hibernating, as in Omarchy, and which plan does it?
- **Context/Nuances**: Today the swapfile also absorbs zram overflow. Used only for hibernation, exhausted memory closes
  an application instead of stalling on the disk, and normal use no longer writes RAM contents to the unencrypted disk.
  Neither laptop had used swap since its last boot, so everyday speed does not change. The cost is losing that reserve,
  which `systemd-oomd` should accompany, and learning only when hibernating that the swapfile cannot be used. Omarchy
  turns the file on with a service before hibernating and tells logind to skip its check for active swap. The file
  keeps its reserved space (15 GiB on the T14s, 63 GiB on the Framework) and its current default size, the detected RAM
  rounded up. The parallel memory interview already has this topic open, adopts `systemd-oomd` in its plan 01-10 and
  amends ADR 0007.
- **User Response**: "es correcto"
- **Decision**: Adopt the Omarchy model, implemented in memory plan 01-10. The T14s test of DEC-011 runs after that
  change, so it is not repeated. The Framework protection, the idle policy and the suspend record do not wait. This plan
  is 01-11, because the memory interview reserves 01-09 and 01-10.
- **Status**: Accepted

## TODO-010
- **Question**: Record DEC-012 in the memory interview.
- **Context/Nuances**: Its artifacts were not edited here, because another session is working on them.
- **Status**: Pending

## DEC-013
- **Question**: Which number does this plan have?
- **Context/Nuances**: Amends the numbering in DEC-012. The memory interview merged its work into one plan, 01-09, which
  includes the hibernation-only swapfile in its second phase. That interview now records the swapfile decision, so
  TODO-010 is resolved.
- **User Response**: "al final la numeración del plan debería de ser uno menos...lo resolvemos?"
- **Decision**: This plan is 01-10. Its Tasks 6 and 7 wait for the swapfile change of memory plan 01-09.
- **Status**: Accepted

## TODO-002 closure
- **Context/Nuances**: Checked on the Framework on 2026-12-30 after a reboot. logind reports hibernation as not
  available and UPower reports `PowerOff`. The menu shows Hibernate disabled instead of hiding it, as it does with every
  unavailable action.
- **Status**: Closed

## TODO-003 closure
- **Context/Nuances**: After the reboot `/sys/power/pm_async` is `1`, and every suspend of 2026-12-30 resumed.
- **Status**: Closed

## TODO-004 closure
- **Context/Nuances**: UPower reports `Hibernate` on the T14s and `PowerOff` on the Framework, so option B of DEC-005 is
  not needed. A real critical battery level was not reached.
- **Status**: Closed

## TODO-005 closure
- **Context/Nuances**: On both laptops, activity cancels the retries, and Stay Awake and a browser video prevent the
  idle suspend. An open SSH session prevented it on the Framework; that case was not run on the T14s.
- **Status**: Closed

## TODO-006 closure
- **Context/Nuances**: The screen turns on with input, unlock and lid open, with and without an external monitor. Three
  corrections were needed: hyprlock patch 0006, a new idle count after unlock and after sleep, and turning the screens on
  when the lid opens. The MSI monitor needs Autoscan off with the T14s. The results are in `docs/procedures/hardware.md`.
- **Status**: Closed

## TODO-007 closure
- **Context/Nuances**: ADR 0058 was accepted on 2026-12-30, before the hook was implemented.
- **Status**: Closed

## TODO-008 update
- **Context/Nuances**: Deferred to the Story 4.9 battery panel plan. The data is available in the DEC-008 file.
- **Status**: Pending

## TODO-001 closure
- **Context/Nuances**: Measured on 2026-12-31: 9.52 Wh in 15 h 26 min, 0.62 W or 0.84 % per hour. The maintainer chose to
  measure with the expansion cards that the laptop always carries, including HDMI and USB-A, instead of without them.
  The part used by the cards is not known. The results are in `docs/procedures/hardware.md`.
- **Status**: Closed

## DEC-011 result
- **Context/Nuances**: Tested on the T14s on 2026-12-31 with a 1-minute delay, and three battery cycles planned instead of
  five, both agreed with the maintainer to save time. In s2idle the timer did not wake the laptop; it hibernated only when
  the lid was opened. With S3, set in the BIOS for the test, it woke by itself but hung while hibernating and lost the
  session. Each mode stopped at its first cycle. The BIOS is back to s2idle. The results are in
  `docs/procedures/hardware.md`.
- **Decision**: Failed. As DEC-009 says, the lid, the menu and the idle step keep using `suspend`.
- **Status**: Closed

## TODO-009 closure
- **Context/Nuances**: Not checked and no longer applicable: `sleep` is not used after the DEC-011 result. Check it if
  DEC-009 is taken up again.
- **Status**: Closed
