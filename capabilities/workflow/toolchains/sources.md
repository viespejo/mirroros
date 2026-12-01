# Language toolchain sources and ownership

| Arch package | Observed version | Role |
|---|---|---|
| [`extra/go`](https://archlinux.org/packages/extra/x86_64/go/) | `2:1.27.4-1` | Baseline Go toolchain |
| [`core/python`](https://archlinux.org/packages/core/x86_64/python/) | `3.14.10-1` | System Python interpreter |
| [`extra/uv`](https://archlinux.org/packages/extra/x86_64/uv/) | `0.13.10-1` | Project environments and isolated Python applications |

Versions were checked against the official Arch package database; they are not pins. Configure records the
installed versions in package evidence. See [ADR 0036](../../../docs/adr/0036-runtime-and-tool-provisioning.md)
and the [Node.js runtime record](../node/sources.md) for the separate NVM delivery.

## Go

The project's `go` and `toolchain` lines select its Go requirements. With `GOTOOLCHAIN=auto`, Go can select
and download a newer toolchain; configure delivers only the Arch baseline. Projects own their tools and build
tags. Use the `tool` directive, or keep tool dependencies in a separate `tools/go.mod` selected with
`-modfile=tools/go.mod`. For a project-local binary, use `GOBIN="$PWD/bin" go install module@version`; for
one-off execution use `go run module@version`, including `go run github.com/fullstorydev/grpcurl/cmd/grpcurl@version`
with an explicit release in place of `version`. User-managed mise remains optional.

No standalone Go tools are declared. Protobuf generators and the compiler must match the project's runtime
and pipeline, so neither the generators nor Arch `protobuf` are declared. Editor-managed Go tools remain with
the editor. `patchelf` has no confirmed shared workflow requirement; install it from Arch only if needed.

## Python

Arch Python ships the PEP 668 externally managed marker: do not install project dependencies into the system
interpreter. Use `uv sync` and `uv.lock` for projects, `uv pip` in a virtual environment for requirements files,
and `uv tool install` or `uvx` for user-owned applications. These cover the selected workflows without declaring
`python-pip` or `python-pipx`.

Projects can use `requires-python` or `.python-version` to select an interpreter; uv can download a managed
interpreter when needed. Set `UV_PYTHON_DOWNLOADS=never` to forbid those downloads. If an Arch Python minor
upgrade breaks tools installed against the system interpreter, reinstall them with
`uv tool upgrade --all --reinstall` or anchor them to a uv-managed interpreter with `uv tool install --python`.
Configure does not migrate existing user applications.
