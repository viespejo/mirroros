# Virtualization workflow sources

| Arch `extra` package | Observed version | Role |
|---|---|---|
| [qemu-desktop](https://archlinux.org/packages/extra/x86_64/qemu-desktop/) | `11.1.3-1` | Graphical (GTK) and headless x86_64 virtualization |
| [edk2-ovmf](https://archlinux.org/packages/extra/any/edk2-ovmf/) | `202608-1` | UEFI firmware at `/usr/share/edk2/x64/OVMF_CODE.4m.fd` for [the reference VM harness](../../../vm/reference/lib/preconditions.sh) |

These versions were observed with `pacman -Si` in the reference VM; they are not pins.

MirrorOS targets x86_64 emulation and does not select `qemu-full`. Libvirt and virt-manager are out of
Story 4.6 ([DEC-010](../../../docs/technical-interviews/story-4-6-runtimes-clis_log.md#dec-010)).
Configure does not change KVM permissions or group membership.
