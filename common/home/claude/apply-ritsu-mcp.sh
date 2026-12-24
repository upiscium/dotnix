#!/usr/bin/env bash
# Merge MCP server definitions into the user-scope `mcpServers` of a Claude
# Code state file (~/.claude.json), leaving every other key untouched.
# An optional 4th argument is a JSON array of server names to remove.
set -euo pipefail

if (( $# != 3 && $# != 4 )); then
  echo "usage: $0 <jq-executable> <claude-json> <servers-json> [remove-json]" >&2
  exit 2
fi
jq_bin="$1" path="$2" servers="$3" remove="${4:-[]}"

if [[ -L "$path" || ( -e "$path" && ! -f "$path" ) ]]; then
  echo "Refusing non-regular Claude state file: $path" >&2
  exit 1
fi

tmp="$(mktemp "${path}.tmp.XXXXXX")"
trap 'rm -f -- "$tmp"' EXIT

if [[ -f "$path" ]]; then
  "$jq_bin" -e --argjson s "$servers" --argjson r "$remove" '
    if type == "object" then .mcpServers = (((.mcpServers // {}) | delpaths([$r[] | [.]])) + $s)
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
