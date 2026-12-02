# ADR 0037: Tailscale service control and panel

## Identifier and title

- **Identifier:** `0037`
- **Title:** Tailscale service control and panel

## Status

Accepted

## Date

2026-12-01

## Context and question

Tailscale is an occasional-use capability. MirrorOS must let the session user start and stop the packaged
service and optionally administer it without granting general root access or connecting anything by default.
The network panel also needs to pause a user-selected exit node during captive-portal sign-in.

## Constraints and decision criteria

- Configure installs the official Arch package and tracked files without changing service state, logging in,
  or granting an operator. The telemetry opt-out takes effect at a subsequent daemon start once systemd has
  loaded the drop-in.
- Avoid a group or sudoers grant, `pkexec`, and any new routing or DNS policy.
- Preserve the shared panel base and the read-only path for a session without operator access.

## Alternatives considered

- An always-on daemon avoids repeated starts but is unnecessary for occasional use.
- Terminal-only control avoids a desktop privilege grant but puts service management and portal recovery
  outside the desktop flow.
- Running the CLI through `pkexec` exposes a larger privileged interface than a fixed oneshot unit.

## Evidence

The [design interview](../technical-interviews/story-4-6-tailscale_log.md) records DEC-014, DEC-015, DEC-017
and DEC-018. The [capability sources](../../capabilities/system/tailscale/sources.md) record the packaged unit
and the native exit-node toggle. Both attended reference-VM checkpoints in plan `02-56` were approved. The
maintainer approved using the tested snapshots rather than repeating VM qualification from the final commit.
Configure converged without changing service state; the local service controls and authenticated operator grant
worked, and other tested verbs or instances fell through to default policy. After a systemd reload, a bounded
logged-out startup and shutdown sample observed no traffic to the resolved log-server addresses.

The simulated portal covered refusal without an operator, pause and restore with an operator, recovery across
shell restart, and discard on service stop. The panel opened the login page from isolated state and could cancel
login by stopping the service. Web authentication was not completed; the missing-link timeout was simulated.
No real captive portal was tested.

With Tailscale 1.104.7 and the corporate VPN connected, the tested corporate and public DNS queries and routes
retained their baseline links. `tailscale0` advertised the current tailnet search domain, `~ts.net` and 65
route-only reverse DNS zones for Tailscale address ranges, without a DNS default route or a catch-all domain.
The reverse zones match the [upstream MagicDNS implementation](https://github.com/tailscale/tailscale/blob/v1.104.7/ipn/ipnlocal/local.go).
A healthy peer resolved through MagicDNS and responded with the corporate VPN connected. Stopping Tailscale
restored the VPN-only DNS and route baseline.

## Decision

1. The configure step installs, but does not manage, `tailscaled.service`. A tracked drop-in sets
   `TS_NO_LOGS_NO_SUPPORT=true` without modifying the vendor defaults or restarting the daemon.
2. A tracked polkit rule handles only `org.freedesktop.systemd1.manage-units` for active, local subjects.
   It returns `YES` for `start` and `stop` of `tailscaled.service`, and `AUTH_SELF` only for `start` of
   `mirroros-tailscale-operator@<their user>.service`. All other requests fall through to default policy.
3. The tracked operator unit is a system oneshot whose only command is `tailscale set --operator=%i`.
   The user initiates and authenticates the grant. It persists in Tailscale state until changed or cleared;
   stopping the daemon does not revoke it.
4. This ADR amends [ADR 0025](0025-shell-panels.md) by reference: the adapted Tailscale panel uses the shared
   `Panel` base, with only the service calls and self-authenticated grant above as an exception to its
   privilege clause. Other calls run as the session user. The panel omits Taildrop and account administration.
   The network panel uses the native toggle and existing NetworkManager connectivity reports for portal recovery.
5. For this qualification, clarify DEC-006 as follows: with MagicDNS enabled, Tailscale may register the
   current tailnet search domain, the parent `~ts.net` route-only domain, and route-only reverse DNS zones for
   Tailscale address ranges. The parent zone also routes names outside the current tailnet suffix. Tailscale
   must not register a DNS default route or a catch-all domain. Corporate names and ordinary public names
   outside those scopes must retain their existing DNS and route selection under
   [ADR 0024](0024-networkmanager-resolved-dns-integration.md), which remains unchanged. This applies only
   without accepted subnet routes or an exit node. No workaround is authorized.

## Consequences and trade-offs

Starting the service can resume an existing connection. The native operator grant covers more than the panel's
controls: it can also change Tailscale preferences through the CLI. The user can elect not to grant it and keep
using terminal administration. Opting out of daemon logging removes those logs from Tailscale support.

## Replacement or reversal boundary

Broader polkit authority, a larger privileged command surface, or a change to the routing and DNS policy requires
an ADR. If coexistence contradicts DEC-006, stop qualification and take the evidence to an ADR.

## Required validation

On the reference VM, verify configure idempotence and service-state preservation, telemetry, polkit allow and
fall-through cases, the authenticated operator grant, identifier-free route and DNS coexistence, and captive-portal
recovery with and without the operator and across a shell restart. Exercise the full panel flow, including keyboard
navigation and the exit-node block while the corporate VPN is active.

## References

- [Story 4.6 P12 interview plan](../technical-interviews/story-4-6-tailscale_plan.md)
- [ADR 0030: Shell-hosted polkit agent and fingerprint](0030-shell-hosted-polkit-agent-and-fingerprint.md)
- [ADR 0033: Session-bound keyboard remapping with Kanata](0033-session-bound-keyboard-remapping-with-kanata.md)

## Superseded by

None.
