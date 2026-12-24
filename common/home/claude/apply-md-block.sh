#!/usr/bin/env bash
# Maintain one marked block in a Markdown file (e.g. ~/.claude/CLAUDE.md).
# Content outside the block is untouched; the block is replaced or appended.
set -euo pipefail

if (( $# != 3 )); then
  echo "usage: $0 <markdown-file> <block-name> <source-file>" >&2
  exit 2
fi
md="$1" name="$2" src="$3"
begin="<!-- ${name}:begin (managed by dotnix; edit there) -->"
end="<!-- ${name}:end -->"

if [[ -L "$md" || ( -e "$md" && ! -f "$md" ) ]]; then
  echo "Refusing non-regular file: $md" >&2
  exit 1
fi
mkdir -p -- "$(dirname -- "$md")"
[[ -f "$md" ]] || : > "$md"
tmp="$(mktemp "$md.tmp.XXXXXX")"
trap 'rm -f -- "$tmp"' EXIT
awk -v b="$begin" -v e="$end" '$0==b{skip=1} !skip{print} $0==e{skip=0}' "$md" > "$tmp"
sed -i -e :a -e '/^\n*$/{$d;N;ba' -e '}' "$tmp"
{ [[ -s "$tmp" ]] && printf '\n'; printf '%s\n' "$begin"; cat -- "$src"; printf '%s\n' "$end"; } >> "$tmp"
if cmp -s -- "$md" "$tmp"; then exit 0; fi
chmod --reference="$md" "$tmp"
mv -f -- "$tmp" "$md"
trap - EXIT
