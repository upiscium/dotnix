#!/usr/bin/env bash
# Merge RITSU MCP server definitions into the user-scope `mcpServers` of a
# Claude Code state file (~/.claude.json), leaving every other key untouched.
set -euo pipefail

if (( $# != 3 )); then
  echo "usage: $0 <jq-executable> <claude-json> <servers-json>" >&2
  exit 2
fi
jq_bin="$1" path="$2" servers="$3"

if [[ -L "$path" || ( -e "$path" && ! -f "$path" ) ]]; then
  echo "Refusing non-regular Claude state file: $path" >&2
  exit 1
fi

tmp="$(mktemp "${path}.tmp.XXXXXX")"
trap 'rm -f -- "$tmp"' EXIT

if [[ -f "$path" ]]; then
  "$jq_bin" -e --argjson s "$servers" '
    if type == "object" then .mcpServers = ((.mcpServers // {}) + $s)
    else error("Claude state file must contain a JSON object") end
  ' "$path" > "$tmp"
else
  printf '{}\n' | "$jq_bin" -e --argjson s "$servers" '.mcpServers = $s' > "$tmp"
fi

chmod 600 "$tmp"
if [[ -f "$path" ]] && cmp -s -- "$path" "$tmp"; then
  exit 0
fi
mv -f -- "$tmp" "$path"
trap - EXIT
