# Shared skills sources

`workflow/shared-skills` prepares `${XDG_DATA_HOME:-$HOME/.local/share}/mirroros/skills` independently of Pi or
Claude. It publishes the complete set atomically and refreshes the recognized MirrorOS store when the owned
payload, external declarations, skills CLI version or manual-skill transformation changes. Unchanged inputs do
not trigger downloads. A complete pre-maintenance MirrorOS store can be refreshed in place; an incomplete,
linked or unrecognized store is preserved and reported as a conflict. Consumers link individual skills only when
initializing absent configurations. Existing configurations, other skill stores and `~/.agents/skills` are not migrated.

## MirrorOS-owned skills

`skills/aikido-mcp/{README.md,SKILL.md}` and `skills/atlassian-mcp/SKILL.md` are maintainer-authored MirrorOS material,
authorized under GPL-3.0-only. The reviewed snapshots are unchanged (SHA256 `e91628ab...27ba`, `6900d543...6f9b`,
`7cc7c7d4...ac03`). The MirrorOS-owned [Atlassian setup README](skills/atlassian-mcp/README.md) (SHA256
`59c10c63...fa84`) uses the public OAuth entry point. No private account setup is shipped. Both skills use mcporter
from [`workflow/agent-tools`](../agent-tools/sources.md); the shared step does not use or authenticate either MCP server.

[`mirroros-maintenance`](skills/mirroros-maintenance/SKILL.md) is MirrorOS-authored under GPL-3.0-only and follows
[ADR 0039](../../../docs/adr/0039-installed-system-maintenance-boundary.md) and the
[maintenance contract](../../../contracts/maintenance.md). If an existing Pi configuration lacks a usable local
skill path, configure reports the one-time link command without writing to that configuration.

## External manual skills

`external-skills` declares the selected paths from `mattpocock/skills` (`teach`, `wait-what`), `humanlayer/skills`
(`show-me`) and `tt-a1i/archify` (`archify`). Their reviewed pins are Git commits
`49dd158d1076134a641b33efb035946536778336`, `653b6411c1f70c275a18e37673b042ff99f67ceb` and
`ba701d20a55ed6f139484d9ead7ff45671fe40eb`, respectively. Each checkout is fetched at the declared commit and
verified before installation; no default branch is resolved.
The [skills CLI](https://registry.npmjs.org/skills/1.7.2) (`1.7.2`, observed Git commit
`671e8c320810d36fed80fac5f1a2c1bf7e82d812`) stages the selected payload in an isolated project with lifecycle scripts
disabled, not in either harness or the user's `~/.agents`. The result must match the checkout before the local
frontmatter amendment. `sources.tsv` records the pins and CLI version when the store is initialized or refreshed.

The only content amendment is `disable-model-invocation: true` in `SKILL.md`. This preserves manual invocation,
not a sandbox. The upstream license and support files remain with each skill. Archify's code terms and third-party
artwork notices (`THIRD_PARTY_NOTICES.md`) remain distinct. External trees are not vendored, and no skill script,
browser or model runs during initialization.
