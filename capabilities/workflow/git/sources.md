# Git sources

- [Arch `extra/git`](https://archlinux.org/packages/extra/x86_64/git/), observed `2.56.1-1` (shared package declaration).
- [Arch `extra/github-cli`](https://archlinux.org/packages/extra/x86_64/github-cli/), observed `2.106.0-1`. Delivered
  without authentication, credential-helper registration or other `gh` configuration. These are repository observations,
  not version pins.
- [Omarchy `quattro` Git config](https://github.com/basecamp/omarchy/blob/quattro/config/git/config) informed the
  portable system defaults and optional user recommendations. MirrorOS owns `/etc/gitconfig` only when it carries
  the managed header. The create-only user seed has no active settings or managed header.
- [Omarchy `quattro` Git setup](https://github.com/basecamp/omarchy/blob/quattro/bin/omarchy-setup-git) is a behavioral
  reference. `mirroros-setup-git` is independently written: Bash prompts in Foot, no `gum`, no GitHub login and no
  identity handled by configure. The optional secondary identity uses Git's remote-URL `includeIf` condition.
  The SCP-style remote uses `git@github.com:*/**`: the initially planned `git@github.com:**` does not match the
  slash in an owner/repository URL.
- The one-time invitation follows the [fingerprint invitation](../../system/fingerprint/sources.md) lifecycle: it
  waits for the notification server, records its marker and disables its user unit before notifying. The interactive
  action uses `notify-send --wait` directly and opens Foot. An existing global email suppresses the notice.

See the [configure procedure](../../../docs/procedures/configure.md#git-identity-and-ssh-agent) for user actions.
