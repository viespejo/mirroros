# Agent tools sources

Public package metadata was checked on 2026-12-01. The distribution and runtime ownership rules follow
[ADR 0036](../../../docs/adr/0036-runtime-and-tool-provisioning.md).

| Tool | Reviewed source and version | Integrity and ownership |
| --- | --- | --- |
| Codex | [Arch extra/openai-codex](https://archlinux.org/packages/extra/x86_64/openai-codex/), x86_64 `0.172.0-1` | Arch package signatures and pacman updates; the version is observed, not pinned. No voice package or Codex defaults. |
| mcporter | [npm metadata](https://registry.npmjs.org/mcporter/0.17.1), `0.17.1`, Node.js `>=24` | Registry SRI `sha512-ukSt7Vjdw3h+7262yRzJ6o9kUcEszvmnKDnxxMgFujD7vcvIOrRo5UjXn8/TAGRP8NbrA4dzsawJG++xQxuW+g==` |
| ccstatusline | [npm metadata](https://registry.npmjs.org/ccstatusline/2.2.34), `2.2.34`, Node.js `>=14.0.0` | Registry SRI `sha512-RREgeGegR19S4e8ukMzPf0E/2TZDuWTBT6iCT483TPP/7X6uqeGH16AUJEcaUsWDd9+3besf1B7ZCLyLJG81fw==` |
| markitdown | [PyPI release metadata](https://pypi.org/pypi/markitdown/0.1.9/json), `0.1.9`, Python `>=3.10,<3.15`, extras `docx,pdf,pptx` | Published SHA256: wheel `52f59c48bea9cf887224c56247f648d68beb7aa7af5a12d414748210c83c20ea`; sdist `8f692236fc104b9251e1b86bdea969c6a1617174fe37eebb78ac6fa62a2894f0`. uv uses the Arch interpreter. |

The npm globals and uv tool converge to the declared versions. The published digests above document the reviewed
release metadata; configure does not maintain independent hash pins or pin transitive packages. npm lifecycle
scripts are disabled and the user's registry configuration is not used. See the [configure procedure](../../../docs/procedures/configure.md#agent-tools)
for Node.js line limits and the five [markitdown recovery cases](../../../docs/procedures/configure.md#markitdown-recovery),
including the Arch Python 3.15 compatibility limit.

## Native agent binaries

- **Claude Code `2.1.330` (Linux x86_64):** selected from Anthropic's [stable pointer](https://downloads.claude.ai/claude-code-releases/stable).
  The [manifest](https://downloads.claude.ai/claude-code-releases/2.1.330/manifest.json) and its
  [detached signature](https://downloads.claude.ai/claude-code-releases/2.1.330/manifest.json.sig) were checked with
  the [official release key](https://downloads.claude.ai/keys/claude-code.asc), vendored unmodified as
  `claude-release-key.asc`. Its fingerprint `31DDDE24DDFAB679F42D7BD2BAA929FF1A7ECACE` matches the
  [official verification instructions](https://code.claude.com/docs/en/setup). The signed SHA256 for the
  [binary](https://downloads.claude.ai/claude-code-releases/2.1.330/linux-x64/claude) is
  `f390eaa0814e6a1bff74cbb47acb74cb9c89d30ced809fe0af5af00c7bfe8ebb`. The official binary is preferred over
  an AUR recipe or an npm installation tied to a Node.js line.
- **Antigravity CLI `1.5.21` (Linux x86_64):** the [official bootstrap script](https://antigravity.google/cli/install.sh)
  was read, not executed, to identify the [platform manifest](https://antigravity-cli-auto-updater-974169037036.us-central1.run.app/manifests/linux_amd64.json).
  The reviewed [versioned archive](https://storage.googleapis.com/antigravity-public/antigravity-cli/1.5.21-6662629461196800/linux-x64/cli_linux_x64.tar.gz)
  has recorded SHA512 `bc704c0539f15dcf6f9b0661a68a2a5c18d63ef5e87061b677200e0c2f44cb93ab8920fd3db609cd54b061559620734955112fdc64900ddaa7c48ad621dc06ae`.
  The manifest is unsigned. An AUR recipe was rejected because a pacman-owned executable would conflict with the
  upstream updater.

The pins cover initialization only. Later updates are owned and verified by the respective upstream updater,
not by MirrorOS.

## Claude Code and ccstatusline defaults

`defaults/claude/` and `defaults/ccstatusline/settings.json` are an allowlisted snapshot of the maintainer's
reviewed defaults, cleared for redistribution under the repository license: Claude `settings.json`, the two
statusline scripts, `CLAUDE.md`, four command templates, and ccstatusline `settings.json`. Ticket-like strings
in the log templates are examples. No credentials, sessions, synced skills or plugin state are shipped.
`statusline-command.sh` omits unused Git counts and uses literal Bash prefix removal for the repository label;
the settings JSON is unchanged.

The maintainer approved preserving `enabledPlugins` (an official-marketplace reference) and
`disabledMcpjsonServers` (aliases for bundled servers) in the literal `settings.json`, deviating from DEC-012's
original exclusions. The plugin itself is not installed. Fresh Claude defaults link the six skills individually
from the [neutral MirrorOS skill store](../shared-skills/sources.md); no content depends on Pi or the maintainer's
personal skill directory. Existing Claude and ccstatusline paths remain user-owned and are never merged.

## mcporter defaults

`defaults/mcporter/mcporter.json` is a MirrorOS-owned, initialize-only file. The Aikido definition follows the
[owned Aikido skill setup](../shared-skills/skills/aikido-mcp/README.md); Atlassian uses the public
[Atlassian MCP endpoint](https://mcp.atlassian.com/v1/mcp) through `mcp-remote`. Review: only those two definitions
are present, no work identifiers are shipped, and Aikido uses only an environment reference. OAuth, tokens and
existing mcporter configuration stay user-owned. Both `npx -y` launches are unpinned. The
[Pi skills](../pi/sources.md) depend on mcporter; Pi installation does not manage it.
