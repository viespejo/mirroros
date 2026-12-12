# Virtualization workflow sources

| Arch `extra` package | Observed version | Role |
|---|---|---|
| [qemu-desktop](https://archlinux.org/packages/extra/x86_64/qemu-desktop/) | `11.1.3-1` | Graphical (GTK) and headless x86_64 virtualization |
| [edk2-ovmf](https://archlinux.org/packages/extra/any/edk2-ovmf/) | `202608-1` | UEFI firmware at `/usr/share/edk2/x64/OVMF_CODE.4m.fd` for [the reference VM harness](../../../vm/reference/lib/preconditions.sh) |
| [virt-viewer](https://archlinux.org/packages/extra/x86_64/virt-viewer/) | `11.0-4` | Packaged [remote-viewer](https://archlinux.org/packages/extra/x86_64/virt-viewer/files/) for direct QEMU SPICE sessions |

QEMU and OVMF versions were observed with `pacman -Si` in the reference VM. The viewer version and
file list were checked in the official Arch `extra` repository. These versions are not pins. The
packaged viewer was used with the local QEMU lab on a MirrorOS Hyprland/Wayland host; pointer
recapture on return is accepted, without a custom viewer build.

MirrorOS targets x86_64 emulation and does not select `qemu-full`. Libvirt and virt-manager are out of
Story 4.6 ([DEC-010](../../../docs/technical-interviews/story-4-6-runtimes-clis_log.md#dec-010)).
Configure does not change KVM permissions or group membership.
