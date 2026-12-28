# ADR 0056: Remote tmux Gate for sudo Fingerprint

## Identifier and title

- **Identifier:** `0056`
- **Title:** Remote tmux Gate for sudo Fingerprint

## Status

`Accepted`

The maintainer chose the approach on 2026-12-28 and it was accepted that day, after the attended check on the T14s.

## Date

`2026-12-28`

## Context and question

[ADR 0030](0030-shell-hosted-polkit-agent-and-fingerprint.md) puts fingerprint before the password in `sudo`. Someone
connected over SSH cannot touch the reader. `pam_fprintd` already skips remote logins, but not inside tmux: there `sudo`
asks for a finger and waits up to 30 seconds before it accepts the password. The maintainer often works this way, from a
phone attached to the laptop's tmux.

How can `sudo` go straight to the password in that case and keep fingerprint for someone at the laptop?

ADR 0030 requires a new ADR for more MirrorOS-owned code in PAM.

## Constraints and decision criteria

- Fingerprint must keep working at the laptop, even while a remote client stays attached to the same tmux session.
- An error must never grant access or remove the password.
- No package is patched or rebuilt.
- The tmux server belongs to the user, so its client must not run as root and its answer is not trusted.

## Alternatives considered

1. **Ask tmux which client was used last (selected).** Separates both cases when local and remote clients share a
   session. Adds one owned script to PAM.
2. **Skip fingerprint while any SSH session is open.** Simpler, but a forgotten connection disables fingerprint at the
   laptop.
3. **Shorten the `pam_fprintd` timeout.** One option, but the wait remains and local users get less time.
4. **Run `sudo` through `ssh localhost`.** Needs no change in PAM, but the user must remember it every time.
5. **Patch `pam_fprintd`.** Would add a local package to maintain.

## Evidence

Collected on 2026-12-28 with `fprintd 1.94.5-2`, `sudo 1.9.17.p2-7`, `pam 1.7.4-1` and `tmux 3.8_a-1`:

- The `pam_fprintd` 1.94.5 source skips fingerprint when `PAM_RHOST` is remote or `sd_session_is_remote()` is true for
  the calling process.
- That function returned 1 in a direct SSH login on the Framework and -61 (no session) in a tmux pane on the T14s. Panes
  run in `tmux-spawn-*.scope` under the user manager, outside any login session.
- In the Framework journal, none of 8 direct SSH `sudo` authentications started fprintd; a ninth was inconclusive
  because fprintd had started 37 seconds earlier. All 7 from its own tmux started it.
- An attended `sudo` over direct SSH on the Framework authenticated without starting fprintd.
- tmux reported separate activity times for a local and an SSH client attached to the same session.
- A waiting `sudo` had real user ID 1000 and effective user ID 0. `pam_exec` without `seteuid` runs its command with the
  real user ID, so a gate in `sudo` runs as the calling user. A first version that expected root always reported "not
  remote" in the attended test and was replaced.
- With the corrected version, three attended `sudo` runs on the T14s used the same tmux window. From the phone, twice,
  `sudo` asked for the password without starting fprintd. At the laptop, between them, it asked for the finger.

## Decision

`/etc/pam.d/sudo` gains one rule immediately before the clamshell gate:

`auth [success=2 default=ignore] pam_exec.so quiet /usr/share/mirroros/hardware/tmux-remote`

`tmux-remote` exits 0 only when the most recently used client of the tmux session that contains the `sudo` terminal
belongs to a login session that logind reports as remote. PAM then skips the clamshell gate and `pam_fprintd` and asks
for the password. Any other result continues as before.

Contract of the script:

- It is delivered as root:root 0755 at the literal path above. It only reads.
- `pam_exec` runs it as the user who called `sudo`. It exits 1 as root, and the rule never uses `seteuid`.
- It takes the terminal from PAM and queries only that user's default tmux server, without starting one.
- The answer only selects between fingerprint and password.
- The tmux and logind queries are each bounded to 2 seconds. Every error means "not remote".

`polkit-1` does not change. This ADR extends ADR 0030, whose other rules stay in force: `lid-closed` and `tmux-remote`
are the only MirrorOS-owned code in PAM.

## Consequences and trade-offs

- From a remote client in tmux, `sudo` asks for the password at once.
- The last client used decides. A key pressed at the laptop just before a remote `sudo` brings the fingerprint prompt
  back, and the reverse skips it once at the laptop.
- A tmux client running inside another tmux on the same machine still looks local. So do other multiplexers
  and tmux servers on a non-default socket.
- Each `sudo` authentication that is not remote logs one more expected `pam_exec` line with exit code 1.
- A process of the same user can influence the answer. It gains nothing: both paths still authenticate.
- `pkexec` from a remote tmux is not covered.

## Replacement or reversal boundary

Remove the rule and the script if `pam_fprintd` or tmux makes remote panes recognizable. Extending the gate to
`polkit-1`, or adding other owned code to PAM, needs a new ADR.

## Required validation

- Tests: remote and local last client, other and detached sessions, no tmux, errors, a stalled server, malformed answers,
  no change of user, and the order of the PAM rules.
- Attended, on a laptop with enrolled prints: `sudo` from a remote client in tmux asks for the password without starting
  fprintd; `sudo` at the laptop in the same session asks for the finger; `sudo` in a local terminal without tmux is
  unchanged. The first two passed on the T14s; the terminal without tmux is covered only by the tests.

## References

- [ADR 0030: Shell-Hosted Polkit Agent and Fingerprint](0030-shell-hosted-polkit-agent-and-fingerprint.md)
- [Fingerprint sources](../../capabilities/system/fingerprint/sources.md)
- [Hardware procedure](../procedures/hardware.md#fingerprint)
- [`pam_fprintd.c` 1.94.5](https://gitlab.freedesktop.org/libfprint/fprintd/-/blob/v1.94.5/pam/pam_fprintd.c)

## Superseded by

`None`
