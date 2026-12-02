# Story 4.6 P12 — Tailscale capability: decision log

Hub: `.agents/story-4-6-hub.md` (P12, D-037). Scope origin: P9 interview
[DEC-008](story-4-6-runtime-manager_log.md#dec-008); captive-portal debt:
[Story 4.4 TODO-023](story-4-4-network-panel_log.md#todo-023) and its guard (DEC-059).

## DEC-001
- **Question**: What is the maintainer's Tailscale usage profile that P12 must serve?
- **Context/Nuances**: D-037 lists service policy, operator privilege, TODO-023, Taildrop, VPN/DNS coexistence and an
  optional Omarchy panel port. Omarchy installs Tailscale as an always-connected service with Taildrop receive, a bar
  panel and an admin web app. The design should follow actual use rather than the Omarchy model.
- **User Response**: Occasional use to reach own machines; an exit node (for example, at home) may be tried when a
  one-off need arises, with no current need; Taildrop is not needed because LocalSend covers file transfer.
- **Decision**: P12 is designed for occasional use. The primary use is reaching other machines on the tailnet; an
  exit node is a possible future one-off use. Taildrop is not delivered (no receive service, no send helper). Because
  an exit node remains possible, TODO-023 stays relevant; whether it becomes automatic or stays manual is decided
  later in this interview.
- **Status**: Accepted

## TODO-001
- **Question**: When does LocalSend become a MirrorOS capability?
- **Context/Nuances**: LocalSend replaces Taildrop for file transfer (DEC-001) but is not delivered by MirrorOS today;
  only its themed icon exists in `capabilities/visual/gtk4`. The maintainer intends to add it in the future.
- **Status**: Pending (outside P12; unowned)

## DEC-002
- **Question**: In which state does configure leave the Tailscale daemon?
- **Context/Nuances**: Options were (A) `tailscaled.service` enabled and started but logged out, or (B) package
  installed with the daemon disabled and started by the user on demand. After a start both behave the same (commands,
  login, operator, captive-portal pause). Real differences: B needs one extra privileged
  `sudo systemctl start tailscaled` per use; on reboot A restores the last state (a machine shut down while connected
  reconnects automatically, exit node included), while B always boots stopped and disconnected. Idle cost of A: one
  root daemon (estimated 30–50 MB, to be measured), negligible CPU, one more local socket, and probable diagnostic log
  upload to Tailscale even when logged out (to be verified). With B and the daemon stopped there is no exit node, so
  a captive-portal pause simply does nothing. An earlier claim that B made the automatic pause pointless was
  corrected.
- **User Response**: Asked about the idle cost and whether everything is the same after a start; accepted B.
- **Decision**: B. Configure installs the Arch `tailscale` package and never enables, starts or connects
  `tailscaled.service`, and never runs `tailscale up`, `login` or `set`. The user starts the daemon when needed and
  may stop it afterwards; every boot starts stopped and disconnected. Pending detail: whether configure leaves a
  user-enabled or running daemon untouched or reports it, decided later in this interview. Diagnostic log upload is
  a separate question.
- **Status**: Accepted

## DEC-003
- **Question**: Is Tailscale's diagnostic log upload disabled?
- **Context/Nuances**: While running, `tailscaled` uploads diagnostic logs (connectivity and connection events) to
  `log.tailscale.com` by default; Tailscale and the ArchWiki document opting out with `TS_NO_LOGS_NO_SUPPORT=true` or
  `--no-logs-no-support`. `/etc/default/tailscaled` is package-owned, so a MirrorOS-owned systemd drop-in avoids
  editing a vendor file. Trade-offs: Tailscale may decline technical support; a tailnet that requires logging (for
  example, network flow logs) refuses to run the node until the setting is removed. Consistent with MirrorOS avoiding
  unrequested network contact (ADR 0028 precedent).
- **User Response**: A; record directly.
- **Decision**: MirrorOS delivers a tracked drop-in under `/etc/systemd/system/tailscaled.service.d/` that sets
  `TS_NO_LOGS_NO_SUPPORT=true`; `/etc/default/tailscaled` is not modified. The procedure documents the support and
  logging-required-tailnet consequences and how to remove the drop-in. Reference-VM validation checks that a started
  daemon makes no connection to the log server. Exact drop-in name and package facts come from the reference VM or
  the Arch repositories.
- **Status**: Accepted

## DEC-004
- **Question**: Is the Tailscale operator privilege used?
- **Context/Nuances**: Without an operator, state-changing commands (`up`, `down`, exit-node selection) need `sudo`;
  `status` does not. Configure cannot grant it because the daemon is stopped and logged out (DEC-002), so only the
  user can, at login with `sudo tailscale up --operator=$USER`. The operator can connect and disconnect, select or
  clear exit nodes, accept or advertise routes, offer the machine as an exit node, publish local ports with
  `serve`/`funnel`, and log out or switch accounts; any process running as that user can do the same without a
  prompt. The automatic captive-portal exit-node pause (Story 4.4 TODO-023) requires it. The recommended option was no
  operator with a manual-only pause.
- **User Response**: B; implement it now so it is ready for future travel.
- **Decision**: The operator privilege is optional and user-granted; configure never grants it. The procedure documents
  the attended login with `--operator=$USER` as a conscious choice and explains its scope. When it is granted, the
  network panel's "Sign in to network" action pauses an active exit node and restores it afterwards; P12 implements
  TODO-023. Open: whether this needs an ADR, the behavior without operator or with the daemon stopped, the pause and
  guard-test design, and reconciling the manual step in `docs/procedures/hardware.md`.
- **Status**: Accepted; superseded in part by DEC-015 (operator also granted from the panel)

## DEC-005
- **Question**: Does the user-granted operator privilege require an ADR?
- **Context/Nuances**: The ADR README requires one for a critical selection, a design-changing prototype outcome or an
  architecture exception. The architecture requires narrowly bounded privileges; ADR 0033 needed an ADR because the
  product granted privileges (udev and polkit rules, dedicated user). ADR 0025 Privilege: panels act as the session
  user through unprivileged services and owned commands, with no `sudo`, `pkexec` or passwordless rule. Under DEC-004
  MirrorOS grants nothing (no polkit rule, group, sudoers entry or Tailscale preference change); the user grants the
  operator with a native Tailscale command and the panel only uses it through an owned command without `sudo`.
  Separately, MagicDNS and ADR 0024 ("NetworkManager remains the sole connection/DNS-policy authority") may need an
  ADR; that is a separate question.
- **User Response**: A; record directly.
- **Decision**: No ADR for the operator privilege. The rationale (user-granted, scope documented, no product-granted
  privilege, within ADR 0025 Privilege) is recorded in the new step's `sources.md` and the procedure; the shell
  `UPSTREAM.md` captive-portal entry cites this interview.
- **Status**: Superseded by DEC-015 (the operator grant is covered by the DEC-014 ADR)

## DEC-006
- **Question**: Is MagicDNS within ADR 0024, or does it need an ADR?
- **Context/Nuances**: ADR 0024 makes NetworkManager the sole connection/DNS-policy authority, with systemd-resolved
  executing per-link policy and no second network manager or custom daemon. With the resolved stub symlink,
  `tailscaled` configures resolved directly over D-Bus, only for its own `tailscale0` link (not managed by
  NetworkManager): nameserver `100.100.100.100`, the tailnet search domain and routing domains such as `~ts.net`
  ([Tailscale Linux DNS](https://tailscale.com/docs/reference/linux-dns)). With an exit node it may take the default
  DNS route, which is the expected exit-node behavior. Known risk: tailscale/tailscale#20138 reports `tailscale0`
  getting `DefaultRoute=yes` even with `--accept-dns=false` (v1.98.4). Options were (A) within ADR 0024 gated by
  qualification, (B) an ADR or amendment now, (C) documenting `--accept-dns=false` and no MagicDNS.
- **User Response**: A; record directly.
- **Decision**: MagicDNS is treated as within ADR 0024: NetworkManager remains the authority over its connections,
  `tailscaled` only sets per-link policy on its own unmanaged link after the user starts and connects it, and MirrorOS
  adds no global resolver configuration and changes no profile. The rationale is recorded in the step's `sources.md`.
  The reference VM must show that (1) without an exit node `tailscale0` handles only tailnet names and public lookups
  stay on the normal link, (2) with the corporate VPN connected at the same time corporate names still use the VPN
  link, and (3) disconnecting restores the prior per-link state. If the evidence contradicts this (for example,
  tailscale/tailscale#20138), work stops and the question is routed to an ADR; no hidden workaround.
- **Status**: Accepted

## DEC-007
- **Question**: Which route combinations with the corporate VPN are supported and qualified?
- **Context/Nuances**: On Linux, Tailscale installs its routes in table 52 through a policy rule evaluated before the
  main table, where OpenConnect (through NetworkManager) installs the corporate routes; any route in table 52 wins
  regardless of prefix length. Table 52 holds tailnet peer addresses (CGNAT `100.64.0.0/10`; collides only if the
  corporate network uses that range), accepted subnet routes (only with `--accept-routes`, off by default on Linux,
  on in Omarchy) and, with an exit node, a default route that also captures corporate traffic. An exit node and the
  corporate VPN therefore do not coexist by design. Making them coexist would need custom exclusions or policy
  routing, the kind of hidden workaround DEC-006 rejects. A home device on the tailnet is available as an exit node
  for qualification.
- **User Response**: A; record directly. A home device is available as an exit node.
- **Decision**: Supported concurrently with the corporate VPN: Tailscale connected without `--accept-routes` and
  without an exit node (reaching own machines). `--accept-routes` is not used by default; the procedure documents it as
  a user option with the overlap warning. An exit node is supported only while the corporate VPN is disconnected; the
  procedure says to disconnect one before using the other. Reference-VM qualification covers (1) tailnet peers
  reachable while corporate routes still use the VPN and disconnecting restores the routes, and (2) separately, an
  exit node through the home device without the corporate VPN, together with the captive-portal pause.
- **Status**: Accepted

## DEC-008
- **Question**: Where does the pause, wait and restore logic of the captive-portal exit-node pause live?
- **Context/Nuances**: The resident network bar widget already asks NetworkManager to recheck connectivity every 10 s
  only while connectivity is Portal or Limited, even with the panel closed (`connectivityPoll`; documented in
  `docs/procedures/hardware.md`); normal connected operation relies on NetworkManager's own schedule. Tailscale's
  native exit-node toggle (local API `set-use-exit-node-enabled`, used by Omarchy) remembers the selected node, so a
  restore returns the same one. Omarchy instead runs a long-lived script that polls
  `nmcli networking connectivity check` every 2 s for 5 minutes and then every 15 s, which would duplicate the
  widget's polling and add network checks (ADR 0028 precedent).
- **User Response**: Asked what the 10-second checks are; after the explanation, chose A and asked to record it
  directly.
- **Decision**: A MirrorOS-owned short command (name to be decided) performs `pause` and `restore` instantly through
  Tailscale's native toggle and keeps a marker in `$XDG_RUNTIME_DIR` recording that MirrorOS paused the exit node. The
  panel calls `pause` before opening the browser; the network widget calls `restore` when NetworkManager reports full
  connectivity, using the existing NetworkManager-driven signal. After a shell restart, an existing marker triggers
  the restore once connectivity is full. No new background process or additional network checks are added.
- **Status**: Accepted

## DEC-009
- **Question**: How does "Sign in to network" behave for each Tailscale state?
- **Context/Nuances**: Reading status (`tailscale status --json`) needs no operator; pausing does. With an active exit
  node the portal page does not load, so opening the browser alone is misleading.
- **User Response**: A; record directly.
- **Decision**: Tailscale absent, daemon stopped or no active exit node: unchanged behavior (open the portal, close the
  panel, no message). Active exit node with operator: pause, open the portal and close the panel; restore on full
  connectivity (DEC-008). Active exit node without operator (pause refused): the browser is not opened and the panel
  stays open with a fixed literal in the style of "Could not open a web browser" (draft: "Turn off the Tailscale exit
  node to sign in"; wording adjustable). The procedure documents the manual step (`sudo tailscale set --exit-node=`)
  and how to grant the operator.
- **Status**: Accepted

## DEC-010
- **Question**: Which notices does the exit-node pause send, and which respect Do Not Disturb?
- **Context/Nuances**: AGENTS.md routes MirrorOS notifications through the shared sender
  (`/usr/bin/mirroros-notification-send`, delivered by `desktop/shell`); its default `mirroros-action` identity
  bypasses Do Not Disturb, and a different `--app-name` makes a notice respect it. Events: (1) exit node paused, traffic
  now leaves directly through the local network; (2) exit node restored, asynchronously; (3) restore failed, traffic
  still bypasses the exit node.
- **User Response**: B; record directly.
- **Decision**: Notices 1 and 2 are informational and respect Do Not Disturb through a dedicated application name
  (draft: `mirroros-tailscale`). Notice 3 uses the default `mirroros-action` identity to bypass Do Not Disturb, with
  critical urgency and a recovery hint. All three go through the shared sender; wording is decided with the
  implementation.
- **Status**: Accepted

## DEC-011
- **Question**: Where does each piece live in the repository?
- **Context/Nuances**: `system/vpn` delivers `vpn-profile` and `vpn-connect` under `/usr/share/mirroros/hardware/` for
  the network panel. Folding Tailscale into `system/network` or `system/vpn` would mix a separate service and its own
  policy into already-qualified capabilities. The current guard (`tests/capabilities/desktop/shell/
  network-panel-model.test.mjs`, Story 4.4 DEC-059) becomes meaningless once the package exists.
- **User Response**: A; record directly.
- **Decision**: New step `capabilities/system/tailscale/`, inserted in `configure-steps` immediately after `system/vpn`
  (later steps shift by one). It owns `packages` (`tailscale`), the telemetry drop-in under
  `/etc/systemd/system/tailscaled.service.d/` (DEC-003), the owned pause/restore command at
  `/usr/share/mirroros/hardware/tailscale-exit-node` (subcommands `pause`, `restore`, possibly `status`) and
  `sources.md` with provenance and the DEC-005 and DEC-006 rationale. `desktop/shell` wires the network widget and
  panel to the command (DEC-008, DEC-009) and updates `UPSTREAM.md` and the model tests. The package guard is replaced
  by tests of the new behavior.
- **Status**: Accepted

## DEC-012
- **Question**: What does configure do when the user has enabled or started `tailscaled`?
- **Context/Nuances**: Resolves the pending detail of DEC-002. Enforcing "disabled" would override a user choice on
  every run; failing would force the user to undo it. Restarting a running daemon after a drop-in change would
  disconnect the user.
- **User Response**: A; record directly.
- **Decision**: Configure neither enables, disables, starts nor stops `tailscaled.service`; the unit state is
  user-owned like the login and the operator. Postconditions cover the installed package, the telemetry drop-in and
  the owned command only. A drop-in change while the daemon is running does not restart it; it applies at the next
  start, and the procedure says so.
- **Status**: Accepted

## DEC-013
- **Question**: Where does the Omarchy Tailscale panel go, and in what form?
- **Context/Nuances**: The Omarchy plugin (`shell/plugins/panels/tailscale/`, about 2,400 lines) assumes an always-on
  daemon, authorizes the operator with `pkexec`, polls `tailscale status --json` every 30 s, and offers in-panel login,
  Mullvad exit nodes, machine rename, account switching and Taildrop. Several conflict with DEC-001, DEC-002, DEC-004,
  DEC-007 and DEC-008 and with ADR 0025 (no `pkexec` in panels; extra Omarchy panels excluded). A separate plan was
  recommended; the maintainer chose P12. Login from the panel only opens Tailscale's web authentication URL, so no
  credential is entered in QML and it remains an attended user action.
- **User Response**: Inside P12; the proposed adaptations are reasonable; the icon is always present because
  Tailscale is always installed, and nothing is queried while the service is stopped.
- **Decision**: P12 includes an adapted port of the Omarchy Tailscale panel without Taildrop. Removed: `pkexec`
  operator authorization, Mullvad exit nodes, machine rename and account switching. Added: a stopped-service state, a
  read-only mode without operator, an exit-node block while the corporate VPN is connected (DEC-007) and coordination
  with the captive-portal pause marker (DEC-008). The bar icon is always present and dynamic (dimmed when stopped,
  normal when connected, highlighted with an active exit node); nothing is queried while the service is stopped.
  Requires amending ADR 0025. P12 grows substantially; a split is assessed when drafting the plan.
- **Status**: Accepted

## DEC-014
- **Question**: How is the Tailscale service started and stopped from the panel?
- **Context/Nuances**: Options were (a) `systemctl start` through standard polkit authentication with the shell agent
  and fingerprint (ADR 0030), no new rule; (b) a MirrorOS polkit rule allowing it without a prompt, like ADR 0033;
  (c) socket activation, not officially supported. Option (b) is a product-granted privilege.
- **User Response**: (b); record directly.
- **Decision**: A MirrorOS-owned polkit rule allows the local, active user to start and stop `tailscaled.service`
  without a prompt. Enabling it at boot is not included; the unit stays disabled (DEC-002, DEC-012) and configure still
  starts nothing. Because MirrorOS grants a privilege, this requires an ADR (ADR 0033 precedent).
- **Status**: Accepted

## DEC-015
- **Question**: How is the operator privilege granted from the panel?
- **Context/Nuances**: polkit cannot authorize `tailscale set --operator` directly: `tailscaled` authorizes its local
  API by caller identity (root or operator), so a root process is needed. `pkexec` (Omarchy) conflicts with ADR 0025
  and runs the full Tailscale CLI as root. A one-shot template unit started through the DEC-014 polkit rule, limited to
  the caller's own instance, follows the ADR 0033 pattern. Granting is a broad, one-time privilege, so it prompts.
- **User Response**: Approved; record directly.
- **Decision**: MirrorOS delivers a one-shot unit `mirroros-tailscale-operator@<user>.service` (provisional name) that
  only runs `tailscale set --operator=<user>`. The panel starts it with `systemctl start` ("Allow control") when the
  service is running without an operator. The DEC-014 polkit rule allows starting only the caller's own instance and
  requires the caller's authentication (`AUTH_SELF`; fingerprint or password through the shell agent, ADR 0030). No
  `pkexec`. The terminal grant (`sudo tailscale up --operator=$USER`) remains documented as an alternative. Supersedes
  DEC-004 in part (the operator is no longer granted only from the terminal) and DEC-005 (the operator grant moves into
  the DEC-014 ADR). The operator scope risk stays accepted and documented; configure still grants nothing. The operator
  persists in daemon state across restarts; a logout or reset may clear it, and the panel then offers "Allow control"
  again.
- **Status**: Accepted

## DEC-016
- **Question**: How does the panel guide each state, including login?
- **Context/Nuances**: Tailscale login needs the operator (or root); it prints a web authentication URL and the
  authentication happens in the browser, so no credential is entered in QML. The maintainer delegated the flow.
- **User Response**: Approved; record directly.
- **Decision**: (1) Stopped: dimmed icon, no queries, "Start" without a prompt (DEC-014). (2) Running without operator:
  read-only view plus "Allow control" with authentication (DEC-015). (3) Logged out or expired key: "Log in" runs
  Tailscale login without `--accept-routes` (DEC-007) and opens the authentication URL in the default browser with
  `uwsm app -- xdg-open` as argv; the panel neither enters nor stores credentials, and shows a failure literal if no
  URL arrives in a bounded time. (4) Logged in: Connect/Disconnect (`up`/`down`), exit-node selection (blocked while
  the corporate VPN is connected), the machine list with IP, name and DNS-name copy, and "Stop". Logout and account
  switching stay CLI-only. The terminal path (`sudo tailscale up --operator=$USER`) remains a documented complete
  alternative. Stopping while the captive-portal pause marker exists discards the marker because no exit node remains
  to restore; coordinated in implementation. Owned text is English literals, as in the other panels.
- **Status**: Accepted

## DEC-017
- **Question**: How are the required ADRs structured?
- **Context/Nuances**: DEC-014 and DEC-015 add a product-granted privilege; DEC-013 amends ADR 0025. Repository
  precedent: ADR 0025 amendments are new ADRs (0026–0029), and `docs/architecture.md` lists each product-granted
  privilege in its privilege model (the Kanata line for ADR 0033). The panel is the rule's only consumer, so two ADRs
  would cross-reference and duplicate context. ADR 0037 is the next free number on all local branches.
- **User Response**: A; record directly.
- **Decision**: One new ADR, "Tailscale service control and panel" (expected 0037), covering the polkit rule (start and
  stop without a prompt; the operator unit limited to the caller's instance with `AUTH_SELF`), the operator unit, and
  the Tailscale panel as an ADR 0025 amendment including the exception to its privilege clause; it cites DEC-006
  without changing ADR 0024. `docs/architecture.md` gains a privilege-model line like Kanata's. Lifecycle: Proposed
  when written; Accepted only after the reference VM passes the privilege and panel checks (P3/ADR 0035 precedent).
- **Status**: Accepted

## DEC-018
- **Question**: What is the exact scope and delivery of the Tailscale polkit rule?
- **Context/Nuances**: The ADR 0033 Kanata rule (packaged under `/usr/share/polkit-1/rules.d/`) handles only
  `org.freedesktop.systemd1.manage-units`, the `start`/`stop` verbs and one unit pattern for a local, active subject,
  plus a logind session proof tied to a device; everything else is `NOT_HANDLED`. Tailscale is an Arch package with no
  MirrorOS recipe; configure already manages privileged files such as the fingerprint PAM stacks. Alternatives were a
  group requirement (no benefit on a single-user system) or a local package recipe (heavier without need).
- **User Response**: A; record directly.
- **Decision**: The rule handles only `org.freedesktop.systemd1.manage-units` for a local, active subject
  (`subject.local && subject.active`), with no group requirement and no session proof. `tailscaled.service`: only
  `start` and `stop`, result `YES` (DEC-014); no `enable`, `restart` or `mask`. `mirroros-tailscale-operator@<user>.service`:
  only `start`, only when the instance equals the requesting user, result `AUTH_SELF` (DEC-015). Everything else is
  `NOT_HANDLED`. The rule (`/etc/polkit-1/rules.d/50-mirroros-tailscale.rules`) and the template unit
  (`/etc/systemd/system/mirroros-tailscale-operator@.service`) are configure-tracked files of `system/tailscale` with
  postconditions.
- **Status**: Accepted

## DEC-019
- **Question**: Which Omarchy revision is the port based on?
- **Context/Nuances**: Shell convention ports from the stable Omarchy release, citing later local commits only when
  they add something specific. `v4.5.0` contains `shell/plugins/panels/tailscale` and
  `omarchy-network-captive-portal` with the exit-node pause. Later plugin commits (renaming connections, labels by
  tailnet) touch features already removed (DEC-013).
- **User Response**: A; confirmed.
- **Decision**: The Tailscale panel and the pause logic are ported from Omarchy `v4.5.0`
  (`ac2690cd7be4f47e4a255f5e2e78d904d436b068`, MIT), the network panel's baseline. Implementation checks the latest
  stable release; if a newer one exists, work stops for a maintainer decision. Provenance goes in
  `capabilities/desktop/shell/UPSTREAM.md` and `capabilities/system/tailscale/sources.md`.
- **Status**: Accepted

## DEC-020
- **Question**: Where and how is P12 validated?
- **Context/Nuances**: D-037 planned an attended T14s coexistence check; D-039 later set the reference VM as default
  unless a check depends on T14s hardware. P10 ran the corporate VPN on the reference VM. Story 4.4 validated the
  captive-portal action with a simulated portal (temporary NetworkManager connectivity configuration), not a real
  portal or browser sign-in. The VM has no fingerprint reader; polkit fingerprint prompting is already qualified under
  ADR 0030.
- **User Response**: A; record directly.
- **Decision**: All P12 validation runs on the reference VM: corporate VPN route and DNS coexistence (DEC-006,
  DEC-007); an exit node through the home device without the corporate VPN; the captive-portal pause with a simulated
  portal covering operator, no operator, stopped service and a shell restart mid-pause (DEC-008–DEC-010); the polkit
  rule (prompt-free start and stop, operator grant with password authentication, denial of uncovered verbs and other
  instances; DEC-018); every panel state of DEC-016 including keyboard and appearance; telemetry (DEC-003); and
  configure reruns (DEC-012). The T14s is not used; the hub marks D-037's planned T14s check superseded by D-039. A
  real hotel portal is not validated and is documented as residual risk.
- **Status**: Accepted

## DEC-021
- **Question**: Is P12 delivered as one plan or two?
- **Context/Nuances**: P12 now has three work blocks with distinct risks: the base capability (step, telemetry
  drop-in, polkit rule, operator unit, exit-node command), the captive-portal pause with coexistence qualification, and
  the adapted panel port with the ADR 0025 amendment; ADR 0037 spans the rule and the panel. A split into two plan files
  under P12 was recommended for separate checkpoints before P7.
- **User Response**: B; record directly.
- **Decision**: A single plan file (`02-56`) delivers all of P12, including writing ADR 0037 as Proposed and accepting
  it after the reference-VM checks. The plan uses intermediate checkpoints between blocks to limit accumulated risk.
- **Status**: Accepted
