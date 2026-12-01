#!/usr/bin/env bats
load ../support

setup() {
  cfg_test_setup
  printf 'CFG_STEPS=(workflow/agent-tools)\n' > "$CFG_TEST_DIR/code/capabilities/configure-steps"
}
teardown() { cfg_test_teardown; }

agent_fixtures() {
  prefix="$CFG_TEST_HOME/.nvm/versions/node/v24.22.0"
  mkdir -p "$prefix/bin"
  ln -s "$(command -v node)" "$prefix/bin/node"
  cat > "$prefix/bin/npm" <<'NPM'
#!/usr/bin/bash
set -eu
[[ "$*" == 'install --global --prefix '* ]] || exit 91
prefix=$4
[[ "$*" == *' --ignore-scripts --no-audit --no-fund --registry=https://registry.npmjs.org/ '* ]] || exit 92
[[ -z "${npm_config_registry:-}${NPM_CONFIG_PREFIX:-}${NPM_CONFIG_USERCONFIG:-}${NPM_CONFIG_GLOBALCONFIG:-}" ]] || exit 93
for config in "${9#*=}" "${10#*=}"; do
  [[ -f "$config" && ! -s "$config" && "$config" == "$PWD/"*.npmrc ]] || exit 94
done
spec=${!#}
name=${spec%@*}
mkdir -p "$prefix/lib/node_modules/$name"
printf '{"version":"%s"}\n' "${spec##*@}" > "$prefix/lib/node_modules/$name/package.json"
ln -sfn /usr/bin/true "$prefix/bin/$name"
printf 'agent npm %s\n' "$spec" >> "$CFG_TEST_CALLS"
NPM
  cat > "$CFG_TEST_DIR/bin/uv" <<'UV'
#!/usr/bin/bash
set -eu
[[ "$UV_NO_CONFIG/$UV_PYTHON_DOWNLOADS" == 1/never && -z "${UV_INDEX_URL:-}${UV_EXTRA_INDEX_URL:-}" ]] || exit 95
root="$UV_TOOL_DIR/markitdown"
case "$*" in
  'tool list --color never')
    if [[ -f "$root/fixture-version" ]]; then printf 'markitdown v%s\n' "$(< "$root/fixture-version")"; fi ;;
  'tool install --python /usr/bin/python --default-index https://pypi.org/simple '*)
    [[ "$*" != *--force* ]] || exit 96
    printf 'agent uv %s\n' "$*" >> "$CFG_TEST_CALLS"
    mkdir -p "$root/bin" "$UV_TOOL_BIN_DIR"
    spec=${!#}
    printf '%s\n' "${spec##*==}" > "$root/fixture-version"
    printf '#!/usr/bin/bash\nprintf "markitdown %s\\n"\n' "${spec##*==}" > "$root/bin/markitdown"
    chmod +x "$root/bin/markitdown"
    ln -sfn "$root/bin/markitdown" "$UV_TOOL_BIN_DIR/markitdown" ;;
  *) exit 97 ;;
esac
UV
  chmod +x "$prefix/bin/npm" "$CFG_TEST_DIR/bin/uv"
  export NPM_CONFIG_PREFIX=/away npm_config_registry=https://registry.invalid/ NPM_CONFIG_USERCONFIG=/away \
    NPM_CONFIG_GLOBALCONFIG=/away UV_INDEX_URL=https://registry.invalid/ UV_EXTRA_INDEX_URL=https://registry.invalid/
  native_fixtures
  for name in aikido-mcp archify atlassian-mcp show-me teach wait-what; do
    mkdir -p "$CFG_TEST_HOME/.local/share/mirroros/skills/$name"
    touch "$CFG_TEST_HOME/.local/share/mirroros/skills/$name/SKILL.md"
  done
  # A dangling link detects any attempt to replace the user's configuration without using personal state.
  ln -s "$CFG_TEST_DIR/private-config" "$CFG_TEST_HOME/.npmrc"
}

native_fixtures() {
  local user="$CFG_TEST_HOME"
  mkdir -p "$user/.local/share/claude/versions" "$user/.local/bin"
  printf '#!/usr/bin/bash\n[[ "$*" == --version ]] || exit 1\nprintf "fixture-version\\n"\n' > "$user/.local/share/claude/versions/fixture"
  cp "$user/.local/share/claude/versions/fixture" "$user/.local/bin/agy"
  chmod +x "$user/.local/share/claude/versions/fixture" "$user/.local/bin/agy"
  ln -s ../share/claude/versions/fixture "$user/.local/bin/claude"
}

check_delivery() {
  agent_fixtures
  first="$CFG_TEST_DIR/agent-first"
  run "$CFG_TEST_ENTRY" "$@" --output "$first"
  [ "$status" -eq 0 ] || { printf '%s\n' "$output"; return 1; }
  [[ "$output" == *'workflow/agent-tools: changed'* ]]
  [ -f "$CFG_TEST_INSTALLED/openai-codex" ]
  [ ! -e "$CFG_TEST_INSTALLED/openai-codex-voice" ]
  grep -Fq 'extra/openai-codex' "$CFG_TEST_CALLS"
  grep -Fxq $'npm:mcporter\thttps://registry.npmjs.org/mcporter\tdeclared\t\t0.17.1' "$first/sources.tsv"
  grep -Fxq $'uv:markitdown\thttps://pypi.org/project/markitdown/0.1.9/\tmarkitdown[docx,pdf,pptx]==0.1.9\t\t0.1.9' "$first/sources.tsv"
  cmp "$CFG_SOURCE_ROOT/capabilities/workflow/agent-tools/defaults/mcporter/mcporter.json" "$CFG_TEST_HOME/.mcporter/mcporter.json"
  [ "$(readlink "$CFG_TEST_HOME/.npmrc")" = "$CFG_TEST_DIR/private-config" ]
  [ ! -e "$CFG_TEST_DIR/private-config" ]
  local name
  for name in aikido-mcp archify atlassian-mcp show-me teach wait-what; do
    [ "$(readlink "$CFG_TEST_HOME/.claude/skills/$name")" = "$CFG_TEST_HOME/.local/share/mirroros/skills/$name" ]
  done
  cmp "$CFG_SOURCE_ROOT/capabilities/workflow/agent-tools/defaults/claude/settings.json" "$CFG_TEST_HOME/.claude/settings.json"
  cmp "$CFG_SOURCE_ROOT/capabilities/workflow/agent-tools/defaults/ccstatusline/settings.json" "$CFG_TEST_HOME/.config/ccstatusline/settings.json"
  printf 'user defaults\n' > "$CFG_TEST_HOME/.claude/settings.json"
  rm -r -- "$CFG_TEST_HOME/.config/ccstatusline"
  ln -s "$CFG_TEST_HOME/nonexistent" "$CFG_TEST_HOME/.config/ccstatusline"

  : > "$CFG_TEST_CALLS"
  run "$CFG_TEST_ENTRY" "$@" --output "$CFG_TEST_DIR/agent-second"
  [ "$status" -eq 0 ]
  [[ "$output" == *'workflow/agent-tools: unchanged'* ]]
  ! grep -Eq '^agent (npm|uv) ' "$CFG_TEST_CALLS"
  cfg_test_no_install
  [ "$(< "$CFG_TEST_HOME/.claude/settings.json")" = 'user defaults' ]
  [ "$(readlink "$CFG_TEST_HOME/.config/ccstatusline")" = "$CFG_TEST_HOME/nonexistent" ]
  [ "$(readlink "$CFG_TEST_HOME/.local/bin/claude")" = ../share/claude/versions/fixture ]
  ! grep -Eq '^(claude|agy)[[:space:]]' "$CFG_TEST_DIR/agent-second/sources.tsv"

  printf '{"version":"0.0.1"}\n' > "$prefix/lib/node_modules/ccstatusline/package.json"
  printf '#!/usr/bin/bash\nexit 1\n' > "$CFG_TEST_HOME/.local/share/uv/tools/markitdown/bin/markitdown"
  printf 'user data\n' > "$CFG_TEST_HOME/.mcporter/mcporter.json"
  run "$CFG_TEST_ENTRY" "$@" --output "$CFG_TEST_DIR/agent-repair"
  [ "$status" -eq 0 ]
  [[ "$output" == *'workflow/agent-tools: changed'* ]]
  grep -Fxq 'agent npm ccstatusline@2.2.34' "$CFG_TEST_CALLS"
  ! grep -q '^agent npm mcporter@' "$CFG_TEST_CALLS"
  grep -Fq -- '--reinstall markitdown[docx,pdf,pptx]==0.1.9' "$CFG_TEST_CALLS"
  [ "$(< "$CFG_TEST_HOME/.mcporter/mcporter.json")" = 'user data' ]

  rm -- "$CFG_TEST_HOME/.local/bin/markitdown" "$CFG_TEST_HOME/.mcporter/mcporter.json"
  ln -s "$CFG_TEST_HOME/not-present" "$CFG_TEST_HOME/.mcporter/mcporter.json"
  run "$CFG_TEST_ENTRY" "$@" --output "$CFG_TEST_DIR/agent-relink"
  [ "$status" -eq 0 ]
  [ "$(readlink "$CFG_TEST_HOME/.mcporter/mcporter.json")" = "$CFG_TEST_HOME/not-present" ]
  rm -- "$CFG_TEST_HOME/.local/bin/markitdown"
  printf 'outside uv\n' > "$CFG_TEST_HOME/.local/bin/markitdown"
  : > "$CFG_TEST_CALLS"
  run "$CFG_TEST_ENTRY" "$@" --output "$CFG_TEST_DIR/agent-conflict"
  [ "$status" -ne 0 ]
  grep -Fq 'move it aside or uninstall it with its original installer' "$CFG_TEST_DIR/agent-conflict/configure.log"
  [ "$(< "$CFG_TEST_HOME/.local/bin/markitdown")" = 'outside uv' ]
  ! grep -q '^agent uv ' "$CFG_TEST_CALLS"
}

@test "running agent tools converge, repair and preserve conflicting user paths" {
  check_delivery
}

@test "target agent tools converge and repair in the target user home" {
  cfg_test_target_context
  check_delivery --target-root "$CFG_TEST_TARGET_ROOT" --user alice
  grep -Fq "arch-chroot $CFG_TEST_TARGET_ROOT runuser -u alice" "$CFG_TEST_CALLS"
}

@test "native agent installers reject a bad signature or digest before publishing" {
  local step="$CFG_SOURCE_ROOT/capabilities/workflow/agent-tools"
  export HOME="$CFG_TEST_HOME"
  export PATH="$CFG_TEST_DIR/bin:$PATH"
  cat > "$CFG_TEST_DIR/bin/gpg" <<'GPG'
#!/usr/bin/bash
case " $* " in
  *' --show-keys '*) printf 'pub:\nfpr:::::::::31DDDE24DDFAB679F42D7BD2BAA929FF1A7ECACE:\n' ;;
  *' --import '*) exit 0 ;;
  *' --verify '*) [[ "${FIXTURE_SIGNATURE:-}" == good ]] ;;
  *) exit 99 ;;
esac
GPG
  cat > "$CFG_TEST_DIR/bin/curl" <<'CURL'
#!/usr/bin/bash
while [[ "$1" != --output ]]; do shift; done
case "$3" in
  */manifest.json) printf '{"version":"2.1.330","platforms":{"linux-x64":{"binary":"claude","checksum":"%064d"}}}\n' 0 > "$2" ;;
  *) printf 'invalid payload\n' > "$2" ;;
esac
CURL
  chmod +x "$CFG_TEST_DIR/bin/"{gpg,curl}
  local key
  key="$(base64 -w0 -- "$step/claude-release-key.asc")"
  run bash "$step/install-claude" apply "$key"
  [ "$status" -eq 4 ]
  [[ "$output" == *'manifest signature verification failed'* ]]
  run env FIXTURE_SIGNATURE=good bash "$step/install-claude" apply "$key"
  [ "$status" -eq 4 ]
  [[ "$output" == *'binary SHA256 verification failed'* ]]
  run bash "$step/install-agy" apply
  [ "$status" -eq 4 ]
  [[ "$output" == *'tarball SHA512 verification failed'* ]]
  [ ! -e "$HOME/.local/bin/claude" ]
  [ ! -e "$HOME/.local/bin/agy" ]
  [ ! -e "$HOME/.local/share/claude/versions" ]
}
