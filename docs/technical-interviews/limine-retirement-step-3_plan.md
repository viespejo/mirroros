# Limine retirement, step 3: consolidated plan

This work completes the third retirement step of
[ADR 0052](../adr/0052-btrfs-systemd-boot-default-and-limine-retirement.md). It removes Limine from maintenance, configure,
boot-first and the package builder. Discovery and planning still recognize an existing Limine installation as a source to
replace.

## Maintenance

The registry loses its `limine` action and `boot-limine` scope. The new runner therefore rejects any candidate whose registry
still has them, including `3412719`. There is no tolerance for old registries: a problem is corrected with a new commit
without Limine, and the contract and procedure say so [DEC-001].

The first update is planned by the previous runner and verified by the new one. That plan has no `boot_layout`, so the new
validator must keep accepting its absence.

## Boot configuration

Maintenance, configure and boot-first recognize only systemd-boot. Limine files left beside a valid systemd-boot configuration
are ignored, so the `ambiguous` layout disappears. This gives up the warning about a half-finished migration, which is
acceptable because no such installation is maintained. A system with only Limine is still blocked before any change
[DEC-002].

## Package builder

The AUR recipe, its build script and the Limine commands are deleted. Every package in the artifact metadata then needs
`recipe_sha256` and `requires`. Metadata of old ISOs that embedded Limine validates only with the code of its own commit;
metadata without `prebuilt_packages`, or with `docker`, stays valid [DEC-003].
