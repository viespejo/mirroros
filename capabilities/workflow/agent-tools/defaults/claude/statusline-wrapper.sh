#!/bin/bash

# Read JSON input once
input=$(cat)

# Get git info from existing script
git_info=$(echo "$input" | bash ~/.claude/statusline-command.sh)

# Compensate width because we prepend git_info before ccstatusline output
# (ccstatusline truncates based on terminal width as if it was the full line)
cols="${COLUMNS:-$(tput cols 2>/dev/null || echo 120)}"
extra=28
context=$(echo "$input" | COLUMNS=$((cols + extra)) npx -y ccstatusline)

# Combine outputs
printf '%s | %s' "$git_info" "$context"
