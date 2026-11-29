# Development tools workflow sources

| Arch `extra` package | Observed version | Role |
|---|---|---|
| [cosign](https://archlinux.org/packages/extra/x86_64/cosign/) | `3.1.3-1` | Artifact signature verification |
| [gitleaks](https://archlinux.org/packages/extra/x86_64/gitleaks/) | `8.30.1-1` | Secret scanning |
| [shellcheck](https://archlinux.org/packages/extra/x86_64/shellcheck/) | `0.11.0-168` | Shell static analysis |
| [bats](https://archlinux.org/packages/extra/any/bats/) | `1.14.0-1` | Bash contract tests |

These versions were observed with `pacman -Si` in the reference VM; they are not pins.

See the prerequisites for [build](../../../docs/procedures/build.md#prerequisites-and-privilege-boundary),
[test](../../../docs/procedures/test.md#prerequisites-and-privilege-boundary) and
[repository validation](../../../docs/procedures/repository-validation.md#prerequisites).
