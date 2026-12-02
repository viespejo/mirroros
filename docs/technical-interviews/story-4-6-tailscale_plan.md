# Story 4.6 P12 — Tailscale capability: consolidated plan

Hub: `.agents/story-4-6-hub.md` (P12, D-037). Decision log: [story-4-6-tailscale_log.md](story-4-6-tailscale_log.md).

## Usage profile

Tailscale is used occasionally, mainly to reach the maintainer's own machines on the tailnet. Routing all traffic
through an exit node (for example, at home) is a possible future one-off use with no current need, so the
captive-portal exit-node problem from Story 4.4 TODO-023 remains in scope for this plan [DEC-001].

## Excluded

Taildrop is not delivered: no receive service and no send helper. File transfer is covered by LocalSend, which is
not yet a MirrorOS capability and is expected to be added later, outside this plan [DEC-001, TODO-001].

## Service policy

Configure installs the Arch `tailscale` package and leaves `tailscaled.service` disabled and stopped; it never
connects, logs in or changes Tailscale preferences. For occasional use the user starts the daemon when needed
(from the panel, see Service control, or with `sudo systemctl start tailscaled`) and connects explicitly, and every boot starts stopped and disconnected, which
meets the "no connection by default" requirement of D-037 more strongly than an idle, logged-out daemon. Once
started, the daemon behaves the same as in the always-on model, including any operator privilege and the
captive-portal exit-node pause; when it is stopped there is no exit node and the pause has nothing to do [DEC-002].
If the user later enables or starts the daemon, configure leaves that unit state alone and checks only the package,
the telemetry drop-in and the owned command; a drop-in change does not restart a running daemon and applies at its
next start [DEC-012].

## Telemetry

Diagnostic log upload to Tailscale is disabled by a MirrorOS-owned systemd drop-in for `tailscaled.service` that sets
`TS_NO_LOGS_NO_SUPPORT=true`, leaving the package-owned `/etc/default/tailscaled` untouched. The procedure explains
that Tailscale may decline support and that a tailnet requiring logs will refuse the node until the drop-in is
removed. The reference VM confirms that a started daemon does not contact the log server [DEC-003].

## Operator privilege

The Tailscale operator privilege is optional and always initiated by the user; configure never grants it. The
procedure states its scope: any process running as that user can then connect, disconnect, change exit nodes and
routes, publish local ports and log out without a prompt. Granting it enables the automatic captive-portal exit-node
pause, which P12 implements so that it is ready for future travel (Story 4.4 TODO-023) [DEC-004]. The panel's "Allow
control" action starts a MirrorOS one-shot unit, `mirroros-tailscale-operator@<user>.service` (provisional name), that
only runs `tailscale set --operator=<user>`; the polkit rule permits only the caller's own instance and asks for the
caller's authentication through the shell agent, with no `pkexec`. The terminal grant at login remains a documented
alternative. Because this is a product mechanism, the operator grant is covered by the same ADR as service control
rather than the earlier no-ADR reasoning; the operator persists in daemon state and the panel offers the grant again if
a logout or reset clears it [DEC-015, superseding DEC-005 and DEC-004 in part].

## DNS and ADR 0024

MagicDNS is kept and treated as within ADR 0024. NetworkManager stays the authority over its own connections, while
`tailscaled`, once the user starts and connects it, sets per-link resolver policy only on its unmanaged `tailscale0`
link; MirrorOS adds no global resolver configuration and changes no connection profile. The step's `sources.md`
records this reasoning. The interpretation is conditional on reference-VM evidence: without an exit node the
Tailscale link handles only tailnet names and public lookups stay on the normal link; with the corporate VPN
connected at the same time corporate names still resolve through the VPN link; and disconnecting restores the prior
per-link state. Evidence to the contrary, such as the reported `DefaultRoute=yes` defect
(tailscale/tailscale#20138), stops the work and routes the question to an ADR instead of a hidden workaround
[DEC-006].

## Routes and supported combinations

Tailscale's routing table is consulted before the main table where the corporate VPN's routes live, so any Tailscale
route wins. The supported concurrent combination is therefore Tailscale connected without `--accept-routes` and
without an exit node, which covers reaching the maintainer's own machines; `--accept-routes` remains a documented user
option with a warning about overlapping ranges. An exit node captures all traffic, including corporate traffic, so it
is supported only while the corporate VPN is disconnected, and the procedure tells the user to disconnect one before
using the other rather than adding custom routing [DEC-007]. The reference VM qualifies peer reachability alongside
intact corporate routes and their restoration on disconnect, and separately an exit node through a home device
without the corporate VPN, together with the captive-portal pause [DEC-007].

## Captive-portal exit-node pause

The pause from Story 4.4 TODO-023 is split between a MirrorOS-owned short command and the shell. The command pauses
or restores the exit node instantly through Tailscale's native toggle, which remembers the selected node, and records
in a marker under `$XDG_RUNTIME_DIR` that MirrorOS performed the pause. "Sign in to network" calls the pause before
opening the browser; the resident network widget, which already asks NetworkManager to recheck connectivity every
10 s only while a portal or limited access is detected, calls the restore once NetworkManager reports full
connectivity, and a marker left across a shell restart is honored the same way. This reuses the existing
NetworkManager signal instead of a second watcher with its own network checks [DEC-008].

Without Tailscale, with the daemon stopped or without an active exit node, "Sign in to network" behaves as today. With
an active exit node and the operator privilege it pauses, opens the portal and closes the panel. When the pause is
refused because no operator was granted, it does not open a portal page that could not load; the panel stays open
with a fixed literal (draft: "Turn off the Tailscale exit node to sign in"), and the procedure explains the manual step
and how to grant the operator [DEC-009].

Notices go through the shared MirrorOS sender. The pause and the later restore are informational and respect Do Not
Disturb through a dedicated application name (draft `mirroros-tailscale`); a failed restore bypasses Do Not Disturb
with critical urgency and a recovery hint, because the user would otherwise not know that traffic still bypasses the
exit node [DEC-010].

## Repository layout

A new configure step, `capabilities/system/tailscale/`, runs immediately after `system/vpn`. It declares the Arch
`tailscale` package, installs the telemetry drop-in and the owned `tailscale-exit-node` command under
`/usr/share/mirroros/hardware/` next to the VPN commands, and records provenance and the operator and DNS rationale in
its `sources.md`. The shell's network widget and panel call that command, with `UPSTREAM.md` and the model tests
updated, and the Story 4.4 package guard is replaced by tests of the new behavior because it has served its purpose
once the package exists [DEC-011].

## Tailscale panel

P12 ports the Omarchy Tailscale panel in adapted form, without Taildrop. It drops the `pkexec` operator authorization,
Mullvad exit nodes, machine rename and account switching, and adds what the earlier decisions require: a
stopped-service state, a read-only mode when no operator was granted, a block on selecting an exit node while the
corporate VPN is connected, and coordination with the captive-portal pause marker. Because Tailscale is always
installed, its bar icon is always present and reflects state (dimmed when stopped, normal when connected, highlighted
with an active exit node); while the service is stopped the shell queries nothing. The panel requires an amendment to
ADR 0025 [DEC-013].

## Service control

The panel starts and stops `tailscaled.service` through a MirrorOS-owned polkit rule that allows the local, active
user to do so without a prompt. Boot-time enablement is not part of it, so the unit stays disabled and configure still
starts nothing. As a product-granted privilege, this needs an ADR in the style of ADR 0033 [DEC-014].

## Panel states and login

The panel guides the user through the service's states. When stopped it is dimmed, queries nothing and offers
"Start". When running without an operator it is read-only and offers "Allow control". When logged out or after the key
expires, "Log in" runs Tailscale's login without accepting subnet routes and opens the web authentication URL in the
default browser, so no credential is entered or stored by the shell, with a failure literal if no URL arrives in time.
Once logged in it offers connect and disconnect, exit-node selection (blocked while the corporate VPN is connected),
the machine list with copy actions, and "Stop". Logout and account switching stay on the command line, and the
terminal remains a complete documented alternative. Stopping the service while a captive-portal pause is pending
discards the pause marker, since there is no exit node left to restore [DEC-016].

## ADR

A single new ADR, "Tailscale service control and panel" (expected 0037), governs the product-granted privileges and
the panel: the polkit rule for prompt-free start and stop, the operator unit limited to the caller's own instance with
self-authentication, and the Tailscale panel as an amendment to ADR 0025, including the exception to its privilege
clause. It cites the MagicDNS interpretation without changing ADR 0024, and `docs/architecture.md` gains a privilege
model line alongside Kanata's. The ADR is written as Proposed and accepted only after the reference VM passes the
privilege and panel checks [DEC-017].

## Polkit rule scope and delivery

Following the Kanata precedent, the rule only handles systemd unit management for a local, active subject and leaves
everything else to the default policy. It allows only start and stop of `tailscaled.service` without a prompt, and only
start of the operator unit instance named after the requesting user, with self-authentication; enable, restart and
mask are not covered, and there is no group or session requirement on a single-user system. Because Tailscale comes
from Arch without a MirrorOS recipe, the rule under `/etc/polkit-1/rules.d/` and the operator template unit under
`/etc/systemd/system/` are tracked files of the `system/tailscale` step with their own postconditions [DEC-018].

## Upstream baseline

The panel and the pause logic are ported from Omarchy `v4.5.0` (`ac2690cd7be4f47e4a255f5e2e78d904d436b068`, MIT), the
same baseline as the network panel; later plugin commits only touch removed features. Implementation confirms the
latest stable release and stops for a maintainer decision if a newer one exists. Provenance is recorded in the shell
`UPSTREAM.md` and the step's `sources.md` [DEC-019].

## Validation

Everything is validated on the reference VM, because no check depends on T14s hardware: the corporate VPN coexistence
for routes and DNS, an exit node through the home device without the corporate VPN, the captive-portal pause against
a simulated portal in the Story 4.4 style (with and without operator, with the service stopped and across a shell
restart), the polkit rule's allowed and denied operations with password authentication, every panel state with keyboard
and appearance checks, the telemetry opt-out and unchanged configure reruns. The hub records D-037's planned T14s check
as superseded by D-039, and the lack of a real hotel portal is kept as a documented residual risk [DEC-020].

## Plan shape

P12 is delivered by a single plan file, `02-56`, covering the base capability, the captive-portal pause with its
coexistence qualification and the adapted panel, from writing ADR 0037 as Proposed to accepting it after the
reference-VM checks. Intermediate checkpoints between those blocks keep the accumulated risk visible before P7
[DEC-021].
