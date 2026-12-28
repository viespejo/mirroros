---
name: mirroros-maintenance
description: Inspect, plan, apply, verify, or safely resume installed MirrorOS maintenance when the operator asks to update the system or follow up on a maintenance notice.
license: GPL-3.0-only
disable-model-invocation: true
---

# Maintain MirrorOS

Use the installed command `/usr/local/lib/mirroros/current/operations/maintenance` (called `maintenance` below). Never run a checkout copy with sudo. For a legacy installation without that path, follow the manual maintenance procedure and use only the trusted migration bootstrap. Keep analysis unprivileged; load the maintainer's nvm environment if needed.

## Inspect and approve

1. Run `maintenance inspect`. Explain installed identity, pending verification and unresolved attempts before planning a new update. If the latest run is pending verification, follow the status `4` workflow below instead of preparing another apply. Review Arch news and the reported official, managed external, and user-managed external packages. Do not manage user-owned foreign packages. For each package in `arch.held`, read the reason recorded in `/etc/pacman.conf`, check whether the available version fixes it, and tell the operator whether to keep or remove the hold before planning. Changing a hold needs separate approval.
2. Select an explicit full candidate commit from a clean maintainer checkout. Run `maintenance plan --checkout PATH --candidate COMMIT`. Present the A-to-B range, proposed actions, blockers, risk approvals, retirements, restart levels, and functional checks. Never infer approval for an inexact A, manual intervention, or the removal of a package. A supported ordinary plan prepares coordinated official Hyprlock inputs itself. Do not send the operator to assemble those archives or turn a manual `--hyprlock-set` review into an apply. If the planner reports a missing reviewed local replacement, follow the maintainer preparation guidance in `docs/procedures/maintenance.md`.
3. If missing `checkupdates` limits the plan to installing `pacman-contrib` without a database refresh, present that preparation as its own plan. For a supported Hyprlock action missing `pactrans`, present the exact `prepare-pacutils` plan separately before building or collecting artifacts. A missing tool does not mean the runner needs replacement. After preparation, inspect and run ordinary `plan` again. Do not bypass blockers.
4. Obtain explicit approval of the ready plan, including `plan_path`, `plan_sha256`, and accepted risks. Keep the matching `run_id`. Do not edit the approved plan, silently replan, or treat a request to update as approval to apply.

## Review a watched upstream fix

If `inspect` reports a closed issue or an `included` kernel in `upstream_fixes`, tell the operator and follow “Watched upstream fixes” in `docs/procedures/maintenance.md` of the reviewed maintainer checkout. Read the upstream reports first; a closed report is not proof of a fix. Before the attended checks, explain that they can lose the session and obtain approval. Propose withdrawing the workaround only after every check passes, as a normal reviewed commit and update. `unavailable` means that nothing is known. If nothing changed, do not mention the entry unless asked.

## Handle a documented blocker

When the installed runner reports a blocker, read `docs/procedures/maintenance.md` and its linked contracts in the reviewed maintainer checkout. Match the precise diagnostic to a documented procedure; do not extend an exception to other failures. If no procedure applies, report the blocker and stop.

If the documented path stops without an executable plan but describes a maintainer-assisted repair review, explicitly offer that review as the next step: “Would you like me to review whether a separate repair is viable for this installation?” Name the blocker and explain that the review authorizes no installation. Do not promise that a repair is available. If there is no documented review path, report the blocker and stop.

When asked to continue, inventory the required inputs and tools yourself. Follow the documented preparation and checks, and propose obtaining missing inputs as one group rather than asking the operator to assemble them. Report any prerequisite you cannot establish. Ask before downloads, builds, or privileged changes. A review-only result is not an executable plan. A documented repair outside the plan requires separate approval of its exact scope and command; do not hand-author a plan or bypass the installed runner. After a verified repair, inspect and plan again for the remaining work.

## Apply interactively and monitor once

Use the absolute installed path in the privileged command. Pass plan paths and other values as literal arguments, not executable shell text. In these Bash examples, `runner`, `plan_path`, and `plan_sha256` hold the exact approved values:

```bash
tmux new-window -t "$(tmux display-message -p '#{session_id}')" -n maintenance \
  sudo -- "$runner" apply --plan "$plan_path" --sha256 "$plan_sha256"
```

Use that command inside the current Tmux session. Otherwise, in a MirrorOS graphical session with Foot and UWSM, launch Foot as a user service so the launcher returns without waiting for the terminal to close:

```bash
uwsm app -t service -- foot -- sudo -- "$runner" apply --plan "$plan_path" --sha256 "$plan_sha256"
```

If neither path is available or the launch definitively fails before starting, show the exact safely quoted `sudo -- … apply --plan … --sha256 …` command for the operator to start interactively. Never pipe, collect, log, or supply credentials. A launcher timeout does not establish that apply failed to start. If the launch is uncertain, check the terminal and recovery state; do not launch apply a second time.

After launch, check `maintenance recover --run RUN-ID` from a separate unprivileged shell. A successful terminal launch alone does not mean apply started. If no summary is available, check whether the apply terminal is still open without reading any credential prompt. Allow a brief, bounded startup check for authentication and preflight; if no summary appears, report that startup is unconfirmed and do not enter a blocking wait. If apply exited without a summary, report the terminal error or exit status if available and consult `maintenance recover` for the latest recorded state. Do not retry automatically.

If the summary already has a terminal result, interpret it directly. Only with a recorded open step, run one unprivileged `maintenance wait --run RUN-ID`. Allow the command's own no-progress timeout (four hours); do not replace it with a poll loop or stream logs. A timeout does not cancel apply.

## Interpret the result

- `0`: report the verified result. `4`: report changes as applied but verification as pending or failed. Check the recorded restart level and affected components; ask separately before rebooting or performing an action outside the approved plan. Never reboot automatically. After an approved reboot, check boot, graphical login, active revision and affected packages. Once required checks are complete, get the operator's explicit confirmation and approval for `sudo maintenance verify --run RUN-ID --confirm-checks`. Use the absolute installed path and the same attended terminal rules as for apply. Confirm closure through `recover --run RUN-ID`. If the installed runner lacks `verify`, report that it cannot record the confirmation. Never edit the journal or reapply just to clear status `4`.
- `2` or `3`: report the blocker or cancellation. Do not substitute another plan or transaction.
- `5` or `6`: use `maintenance recover --run RUN-ID` or `maintenance recover` to diagnose; read detailed logs only as needed. Do not assume failure rolled back changes. Resume only if the journal identifies an approved safe retry, using `sudo maintenance recover --resume RUN-ID` with the absolute installed command in the same kind of interactive terminal, followed by one blocking wait. Never automatically repeat a completed Arch upgrade. A different plan or out-of-plan repair requires approval.

Do not ask for per-step confirmation for actions already approved. If the operator prefers to work manually, give them the exact commands and refer to `docs/procedures/maintenance.md` in the MirrorOS checkout.
