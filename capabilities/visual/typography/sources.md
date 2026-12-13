# Typography sources and ownership

## Policy

`55-mirroros-typography.conf` is MirrorOS-owned native Fontconfig configuration
([Story 4.8 typography DEC-001](../../../docs/technical-interviews/story-4-8-typography_log.md)). It prefers:

| Generic family | Preferred family | Package |
|---|---|---|
| `monospace` | JetBrainsMono Nerd Font | `ttf-jetbrains-mono-nerd` |
| `sans-serif`, `system-ui` | Liberation Sans | `ttf-liberation` |
| `serif` | Liberation Serif | `ttf-liberation` |

Each generic family also accepts Noto Color Emoji (`noto-fonts-emoji`) after itself, so emoji code points keep a
color fallback. Only `<alias>` preferences are used: they prepend to the generic family and never replace an
explicit family request.

## Delivery

| Item | Location | Owner |
|---|---|---|
| Policy | `/etc/fonts/conf.d/55-mirroros-typography.conf` | MirrorOS, `cfg_tracked_file` |
| Delivery record | `/var/lib/mirroros/configure/delivered/etc/fonts/conf.d/55-mirroros-typography.conf.sha256` | MirrorOS |

Arch's `fontconfig` links its defaults from `/usr/share/fontconfig/conf.default` into `/etc/fonts/conf.d`, where
files load in lexical order. Priority 55 runs after `50-user.conf`, so personal `~/.config/fontconfig` preferences
are prepended first and win, and before `60-latin.conf`, so its distribution fallbacks (Noto, DejaVu) follow the
MirrorOS preference. The policy is a regular file, not a link into `conf.avail`, and is not touched by the package's
configuration hook. An absent policy is created; an identical rerun changes nothing; an edited, unknown or linked
file at that path is reported with its path and the step fails without overwriting it. Fontconfig reads rules
when an application initializes it, so running applications see the policy at their next start; no cache
rebuild is required for configuration-only changes.

Because `cfg_managed` recognizes only line comments, the managed marker is a `#` line inside the leading XML
comment.

## Packages

Package facts are from the current Arch repositories (archlinux.org package search, 2026-12-12). They are
observations, not pins.

| Package | Repository | Reviewed version |
|---|---|---|
| `fontconfig` | `extra` | 2.18.4-1 |
| `ttf-jetbrains-mono-nerd` | `extra` | 3.5.1-2 |
| `ttf-liberation` | `extra` | 2.1.5-2 |
| `noto-fonts-emoji` | `extra` | 1:20260924-1 |

`ttf-jetbrains-mono-nerd` and `noto-fonts-emoji` are also declared by `desktop/terminal`, and `ttf-liberation`
by `desktop/shell` and `desktop/browser`; the shared package validation deduplicates them. Each step keeps its
own direct dependency.

## Attribution

The family choices and the emoji `<accept>` fallback are adapted from Omarchy v4.5.0
(`ac2690cd7be4f47e4a255f5e2e78d904d436b068`), `default/fontconfig/conf.avail/50-omarchy.conf`, MIT License,
Copyright (c) David Heinemeier Hansson. MirrorOS does not copy Omarchy's `assign` match rules, CJK and Arabic
language rules, Nerd Font acceptance for sans-serif, or browser compatibility aliases (`ui-monospace`,
`-apple-system`, `BlinkMacSystemFont`); the generic families use `<prefer>` instead of replacement.
