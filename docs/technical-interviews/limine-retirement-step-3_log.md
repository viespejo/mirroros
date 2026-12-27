# Limine retirement, step 3: decision log

## DEC-001
- **Question**: Must the new maintenance runner be able to plan a revision older than this change?
- **Context/Nuances**: The runner validates the package registry of the candidate. Without the `limine` action it rejects
  every commit whose registry still has it, including `3412719`. The first update is not affected, because the previous
  runner plans it. Option B was to ignore old `limine` entries, at the cost of a permanent exception in the code.
- **User Response**: A.
- **Decision**: Do not support it. Recovery always uses a new commit without Limine. Document this in
  `contracts/maintenance.md` and `docs/procedures/maintenance.md`, and test the rejection.
- **Status**: Accepted

## DEC-002
- **Question**: What happens when Limine leftovers exist beside a valid systemd-boot configuration?
- **Context/Nuances**: Maintenance, configure and boot-first currently stop when both configurations exist. Ignoring the
  leftovers loses the warning about a half-finished migration, but no such installation is maintained. Option B was to keep
  the detection only to block, with Limine code and tests in three places.
- **User Response**: A.
- **Decision**: Ignore the leftovers when systemd-boot is valid. The `ambiguous` layout disappears. A system with only Limine
  stays blocked and nothing is written. Adapt the ambiguity tests and both contracts.
- **Status**: Accepted

## DEC-003
- **Question**: Must artifact metadata of ISOs that embedded Limine stay valid?
- **Context/Nuances**: `docs/procedures/build.md` promises it. The validator runs only during the ISO build and in
  `validate-bundle`, and the only ISO in the local `dist/` has no Limine packages. Option B was to keep the old form as
  read-only, with a branch and tests for a format that is no longer produced.
- **User Response**: A.
- **Decision**: Require `recipe_sha256` and `requires` for every package. Old ISOs with Limine validate with the code of their
  own commit. Metadata without `prebuilt_packages`, or with `docker`, stays valid. Correct `build.md` and test the rejection.
- **Status**: Accepted
