# Tailscale sources and ownership

`tailscale` comes from Arch `extra` (MIT). The [package index](https://archlinux.org/packages/extra/x86_64/tailscale/),
[tagged package recipe](https://gitlab.archlinux.org/archlinux/packaging/packages/tailscale/-/blob/1.104.7-1/PKGBUILD)
and the official mirror archive `tailscale-1.104.7-1-x86_64.pkg.tar.zst` were checked. This is a package observation,
not a version pin. The observed files were:

| Packaged file | Contents relevant to MirrorOS | SHA-256 |
|---|---|---|
| `usr/lib/systemd/system/tailscaled.service` | Reads `/etc/default/tailscaled`, starts the daemon with socket `/run/tailscale/tailscaled.sock`, and can be enabled for `multi-user.target` | `b975caad21103ab3086998b56e0003181e7473819921226bb22d243a4df7e7f6` |
| `etc/default/tailscaled` | Sets `PORT="41641"` and `FLAGS=""`; does not set the logs opt-out | `dccbbcb1f19cf455e41c9f2551733ab92433d162bd7d17564390db21f76bff93` |

Configure leaves the vendor files and service state alone. The tracked `10-mirroros-no-logs.conf` opt-out
applies at a subsequent daemon start after systemd loads it. On the reference VM the already-loaded unit
needed a manual manager reload to recognize the drop-in. The step only installs and checks the package and
tracked files.

## Privilege and DNS

[ADR 0037](../../../docs/adr/0037-tailscale-service-control-and-panel.md) governs the polkit rule and unit.
Only a local, active caller can start or stop `tailscaled.service` without a prompt or authenticate to start
its own operator instance. The unit runs only `tailscale set --operator=<user>`. The grant persists after
stopping and permits native Tailscale preference changes, not just the operations offered by the panel.
Configure does not grant it. No group, sudoers or `pkexec` integration is installed.

DEC-006 in the [design interview](../../../docs/technical-interviews/story-4-6-tailscale_log.md#dec-006)
interprets MagicDNS as split DNS: `tailscale0` must not take over ordinary or corporate DNS. ADR 0037 clarifies
that the current tailnet search domain, route-only parent `~ts.net` and reverse zones for Tailscale address
ranges are in scope. No change to [ADR 0024](../../../docs/adr/0024-networkmanager-resolved-dns-integration.md)
or to NetworkManager, resolved or VPN routing is delivered. The reference VM verified coexistence without
accepted subnet routes or an exit node; contradictory evidence must go to an ADR.

## Exit-node command

`tailscale-exit-node` is MirrorOS-owned (GPL-3.0-only). The native toggle approach comes from the MIT-licensed
[Omarchy v4.5.0 captive-portal helper](https://github.com/basecamp/omarchy/blob/ac2690cd7be4f47e4a255f5e2e78d904d436b068/bin/omarchy-network-captive-portal)
([license](https://github.com/basecamp/omarchy/blob/ac2690cd7be4f47e4a255f5e2e78d904d436b068/LICENSE)). The command
uses the same Tailscale [LocalAPI endpoint](https://github.com/tailscale/tailscale/blob/v1.104.7/ipn/localapi/localapi.go)
without copying Omarchy code, launching a browser, monitoring the network or managing a window. The daemon checks
the operator permission on the socket. `curl` and `jq` come from the canonical configure steps.

`pause`, `restore` and `status` use `$XDG_RUNTIME_DIR/mirroros-tailscale-exit-node.paused`. `status` only reads the
marker. A successful restore removes it; an uncertain result keeps it for recovery. No status JSON, selected peer,
tailnet or host identifiers are written to the marker or notices. The shared sender respects Do Not Disturb for
pause and restore and bypasses it for critical restore failure.
