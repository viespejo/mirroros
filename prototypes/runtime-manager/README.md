# Track 8 — Runtime and tool manager

## Question

Can Arch-packaged mise replace NVM for Node.js and manage language runtimes and selected user CLIs without
losing configure-time convergence, provenance, or reliable activation? Does measuring editor and Pi preparation
justify deferring any work until first use? The comparison baseline is Arch packages, NVM, and reviewed
PKGBUILDs or verified upstream binaries for tools outside Arch.

## Scenario

Use a disposable qcow2 overlay of the powered-off reference VM with a **distinct hostname**. Never run this
track on the fixed reference VM or the T14s. Use public upstreams without a VPN or private registry. Use
separate writable checkouts of the same revision on the overlay:

- **Migration:** the configured user, from a login session with its delivered NVM, Pi, and editor state intact.
- **Clean:** a new non-root user without editor, Pi, or runtime-manager state, from a login session.

## Design

1. As the configured user, run `./install --expect-host "$lab_host"` in an attended terminal. The only elevated
   install action is the Arch mise transaction. The package status records result, whether the package was added,
   and its Arch version. Do not retry over an incomplete transaction without reviewing the status.
2. From each user's checkout, run `./probe --expect-host "$lab_host" --scenario migration|clean`, substituting
   the respective scenario. The probe isolates HOME, XDG directories, mise settings and zsh startup. It retains
   the login PATH for comparison and enables `.nvmrc` for Node.js only. It tests an eager install and repeat
   install, lock artifacts, tool execution, activation, missing-version behavior and the pacman PATH boundary.
   Compare the initial v24 project with projects selecting a different v24 patch and v22; test that npm globals
   need reinstalling and work after reinstall. A failed case still yields a row and makes the overall probe fail.
3. In the clean scenario, time the three editor preparation commands against a temporary clone, before the
   standalone JSON language server case. The Pi case times the public pi-config clone, version selection,
   npm global and locked dependency installations, and their checks. The Pi add-on versions come from
   `workflow/pi`; Pi's version itself is resolved by the delivered selector. Neither user's live editor, Pi,
   NVM nor managed shell files are changed.
4. Read only `status.tsv` and `cases.tsv` under the ignored `evidence/prototypes/runtime-manager/<run>/` paths.
   Case rows contain the case ID, scenario, result, duration in milliseconds, allowlisted version tokens and
   the local `mise.lock` SHA-256 when a lock exists. A hash identifies a lockfile; it is not proof of its
   contents or of independent artifact verification. No raw output or lockfile is read back as evidence.
5. After the gate and explicit cleanup approval, run `./uninstall --expect-host "$lab_host" --confirm-reset`
   as the clean user first, then from the configured user's original checkout. This deletes the user's standard
   mise data, config, cache and state directories (including any pre-existing mise state on the overlay), as
   well as the isolated prototype directory. Only the checkout with a record of adding mise removes the system
   package. Check each cleanup status; the maintainer then discards the overlay.

Evaluate convergence, provenance, activation and Node.js consumers per DEC-005. A category that misses a
criterion goes to the maintainer for a bounded adaptation and rerun, partial acceptance, or the baseline.
Stop and reopen the interview if adaptation would change DEC-001–DEC-004. No product deployment, P10 CLIs,
tailscale, AUR builds or global lazy declarations are in scope.

## Results
