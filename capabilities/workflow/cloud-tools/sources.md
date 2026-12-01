# Cloud tool sources and ownership

| Arch `extra` package | Observed version | Role |
|---|---|---|
| [helm](https://archlinux.org/packages/extra/x86_64/helm/) | `4.3.0-1` | Kubernetes chart CLI |
| [terraform](https://archlinux.org/packages/extra/x86_64/terraform/) | `1.15.9-1` | Infrastructure provisioning CLI |

Versions were checked against the official Arch package database; they are not pins. Configure records the
installed versions in package evidence.

Terraform 1.x supports upgrades within the compatibility line, not arbitrary downgrades. A newer CLI can
write shared state that an older CLI cannot read. Follow the project's and team's Terraform version for shared
state instead of assuming the rolling Arch package is safe for that state.

P11 selects the [pinned Google Cloud SDK components](../pi/sources.md#pinned-sdk-components) for `kubectl` and its GKE authentication plugin,
not Arch `kubectl`. `stern` and `skaffold` are not declared: neither has a confirmed shared workflow need.
