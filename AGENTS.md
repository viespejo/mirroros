# Repository rules

- Treat [`docs/architecture.md`](docs/architecture.md) and accepted ADRs as normative.
- Follow the architecture's language and privilege boundaries; use the [Archiso update procedure](docs/procedures/update-archiso.md) for vendor updates.
- Leave ignored local documentation tooling, including `docs/.obsidian/`, untouched.
- Keep MirrorOS-owned content off `vendor/archiso-releng`.
- Never commit secrets, personal configuration, or generated outputs (`build/`, `dist/`, or `evidence/`).
- Do not resolve prototype-gated decisions prematurely; route them through an ADR.
- Require an ADR only under [When an ADR is required](docs/adr/README.md#when-an-adr-is-required). Applying an
  accepted decision to a new consumer within its boundaries is routine: record provenance in the governing
  `sources.md` or `UPSTREAM.md`, not in a new ADR.
- Update attribution, tests, and documentation together with the change they govern.
- Run only the tests for the changed code and closely related tests that the change can affect; select them by file
  or with `bats -f`. Full suites are slow: run them only when the user asks.
- Create temporary Git worktrees under `${XDG_CACHE_HOME:-~/.cache}/mirroros/worktrees/`, never beside the checkout.
  Tell the user when you create one. When finished, copy any results worth keeping and remove it with
  `git worktree remove`.
- Open applications from MirrorOS-owned shortcuts, panels and scripts with `mirroros-launch`, never with `uwsm app`
  directly (ADR 0057). When adding or changing a launch, run `tests/capabilities/desktop/terminal/launch.bats`.
- Route notifications from MirrorOS-owned processes through the shared MirrorOS notification sender unless
  the caller needs to wait for a user action or dismissal. In that case, use `notify-send --wait` directly
  (for example, the fingerprint invitation service). The shared sender's default application name,
  `mirroros-action`, bypasses Do Not Disturb. For notices that should respect Do Not Disturb, explicitly set
  a different application name with `--app-name`. The notification server enforces delivery and expiration.
- Derive vendor package facts (versions, packaged file contents and hashes, defaults) from the development host when it
  runs MirrorOS, otherwise from the reference VM. Use the current Arch repositories for packages not installed there.
  Take facts only from unmodified package files (`pacman -Qkk <package>`), never from local configuration. Record the
  source, version and date in the governing `sources.md`.
- On the reference VM, the shell adds Node.js to `PATH` through `nvm`. Non-interactive SSH may not load it;
  initialize `nvm` explicitly or use the installed `~/.nvm/versions/node/<version>/bin/node` directly.
- Never add MirrorOS license headers to unmodified vendor files.
- Treat `.agents/` as local workflow tooling outside the product runtime and authoritative source control; see [README.md — Workflow tooling](README.md#workflow-tooling).
