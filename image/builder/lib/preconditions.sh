#!/usr/bin/bash

# shellcheck disable=SC2034 # Read by the build orchestrator after argument parsing.
BUILD_NO_CACHE=0

preconditions_parse_arguments() {
  # shellcheck disable=SC2034 # Read by the build orchestrator after argument parsing.
  BUILD_NO_CACHE=0

  if [[ "$#" -eq 0 ]]; then
    return 0
  fi

  if [[ "$#" -eq 1 && "$1" == '--no-cache' ]]; then
    # shellcheck disable=SC2034 # Read by the build orchestrator after argument parsing.
    BUILD_NO_CACHE=1
    return 0
  fi

  printf 'MirrorOS build: unsupported argument(s):' >&2
  printf ' %q' "$@" >&2
  printf '\nAccepted forms: operations/build, operations/build --no-cache, operations/build --help.\n' >&2
  return 2
}

preconditions_check_user() {
  local effective_uid="$1"

  if [[ "$effective_uid" -eq 0 ]]; then
    printf '%s\n' \
      'MirrorOS build: do not run as root; run as a normal user with local rootless Podman.' >&2
    return 2
  fi
}

preconditions_check_tools() {
  local tool

  for tool in podman cosign gitleaks git node flock timeout; do
    if ! command -v "$tool" >/dev/null 2>&1; then
      printf 'MirrorOS build: required tool is missing: %s. Install it and retry; no host remediation is attempted.\n' \
        "$tool" >&2
      return 2
    fi
  done
}

preconditions_check_podman_access() {
  local rootless

  # --syslog is local-only: fail closed if the client or its configuration forces remote mode.
  if rootless="$(podman --remote=false --syslog=false info --format '{{.Host.Security.Rootless}}' 2>/dev/null)" && \
    [[ "$rootless" == 'true' ]]; then
    return 0
  fi

  printf '%s\n' \
    'MirrorOS build: could not confirm local rootless Podman. As your normal user, check podman --remote=false --syslog=false info and your rootless Podman configuration, then retry; no sudo fallback or host remediation is attempted.' >&2
  return 2
}
