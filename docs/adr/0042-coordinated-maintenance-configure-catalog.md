# ADR 0042: Preserve the reviewed Arch catalog through coordinated maintenance

## Status

Accepted. This extends the catalog lifetime defined by [ADR 0041](0041-hyprlock-transition-dependency-additions.md). It does not authorize changing an installed runner or recovering an existing attempt.

## Context

The coordinated Hyprlock additions action uses approved `core` and `extra` sync databases in a private mount namespace. That namespace ends with the package transaction, so the subsequent `configure` step sees the older live sync databases. The installed package database is already updated. Configure's `pacman -Sp` checks can then attempt to resolve older packages and report them as missing when pacman is actually rejecting incompatible downgrades. A normal safe resume skips completed package actions but sees the same stale catalog.

In one attended installation, the coordinated Arch and Limine steps completed, and configure stopped on PipeWire and Hyprland declarations. `pacman -Dk` passed. The protected catalog files matched the approved plan, and a read-only private-mount preview resolved all four affected declarations to the installed versions. This evidence does not establish full configure, recovery, activation, or reboot behavior.

## Decision

1. For a plan with a completed `arch-upgrade-hyprlock-additions` action, run configure against that action's exact protected sync catalog on first execution and on an eligible `recover --resume`. The installed, root-owned runner owns the handoff; accept no operator-supplied catalog or path. Do not repeat the Arch or Limine steps or refresh the live sync databases.
2. Retain an unambiguous root-owned catalog handoff as part of the attempt. At configure entry, require the recorded attempt, approved plan and completed action to agree. Check the exact file set, root ownership and permissions, lack of symlinks, and every database digest against the approved plan. If the handoff is absent, ambiguous, or invalid, stop before running configure and report the catalog failure distinctly. Do not fall back to user-owned inputs or to the live catalog.
3. Mount only the verified `sync` directory read-only inside a private namespace for configure. Keep the live package inventory and package-manager lock, normal signature policy and hooks, and existing root-to-user transitions. Make only the public catalog files readable to unprivileged configure children and the package downloader; do not expose the private evidence directory. Keep configure's existing package scope and checks. If an exact package is unavailable, stop rather than refreshing the catalog or weakening checks. Leave ordinary maintenance and standalone configure unchanged.
4. A fixed runner may recognize a pre-fix failed attempt only through an explicitly qualified compatibility path that locates one intact root-owned catalog and binds it to the original approved hashes and the completed action. Separately qualify trusted delivery to installations that cannot activate a new revision. Do not modify the approved plan or journal, execute a checkout as root, or install a runner from the blocked candidate to authorize its own activation.

## Alternatives

- Refresh the live catalog before resuming: the new catalog may differ from the approved transaction and affect configure package selection. Reject.
- Treat installed packages as sufficient for all configure checks: this does not address missing packages or subsequent resolver calls. Reject as a complete fix.
- Persist the reviewed catalog in the live sync directory: changes the host catalog and extends effects beyond configure. Prefer a scoped, private mount.

## Required validation

- Reproduce the stale-catalog failure with the live catalog older than the installed packages. Verify first-run configure succeeds with the approved catalog and the host catalog remains byte-for-byte unchanged.
- Force a normal configure failure and resume. Verify configure sees the same catalog, both completed package actions occur only once, and activation happens only after successful configure.
- Reject missing, modified, symlinked, and ambiguous catalogs before configure. Exercise catalog readability for unprivileged children and the configured downloader without exposing protected evidence or changing the package lock or trust policy.
- Qualify full maintenance and post-reboot verification on a disposable Btrfs/Snapper/Limine installation. Qualify pre-fix recovery and trusted runner delivery separately before offering them to already-blocked installations.
- Update the maintenance contract, operator procedure and regression tests with implementation. Do not advertise recovery before the applicable qualification passes.

## Superseded by

None.
