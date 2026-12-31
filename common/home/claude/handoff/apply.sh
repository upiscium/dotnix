#!/usr/bin/env bash
# Install the session-handoff setup into one Claude config dir without
# replacing user-owned files:
#  - copies the skills this repo manages (never deletes others)
#  - sets the handoff hooks in settings.json `.hooks` (other hooks untouched;
#    entries whose command path contains "-claude-handoff-hooks/" are ours)
#  - maintains a marked block in CLAUDE.md (content outside it is untouched)
set -euo pipefail

if (( $# != 4 )); then
  echo "usage: $0 <jq-executable> <config-dir> <source-dir> <hooks-dir>" >&2
  exit 2
fi
jq_bin="$1" config_dir="$2" src="$3" hooks="$4"
begin='<!-- handoff:begin (managed by dotnix common/home/claude/handoff; edit there) -->'
end='<!-- handoff:end -->'

for p in "$config_dir" "$config_dir/settings.json" "$config_dir/CLAUDE.md"; do
  if [[ -L "$p" ]]; then echo "Refusing symlink: $p" >&2; exit 1; fi
done
mkdir -p -- "$config_dir/skills"

for d in "$src"/skills/*/; do
  name="$(basename "$d")"
  mkdir -p -- "$config_dir/skills/$name"
  install -m 0644 -- "$d/SKILL.md" "$config_dir/skills/$name/SKILL.md"
done

settings="$config_dir/settings.json"
[[ -f "$settings" ]] || printf '{}\n' > "$settings"
tmp="$(mktemp "$settings.tmp.XXXXXX")"
"$jq_bin" -e --arg start "$hooks/handoff-start" --arg record "$hooks/handoff-record" '
  def ours: (.hooks // []) | any(.command | test("-claude-handoff-hooks/"));
  def entry($cmd): {hooks: [{type: "command", command: $cmd, timeout: 15}]};
  def set($event; $cmd):
    .hooks[$event] = (((.hooks[$event] // []) | map(select(ours | not))) + [entry($cmd)]);
  if type != "object" then error("settings.json must contain a JSON object")
  else .hooks = (.hooks // {})
    | set("SessionStart"; $start)
    | set("Stop"; $record)
    | set("StopFailure"; $record)
    | set("PreCompact"; $record)
    | set("SessionEnd"; $record)
  end' "$settings" > "$tmp" || { rm -f -- "$tmp"; exit 1; }
chmod 600 "$tmp"
if cmp -s -- "$settings" "$tmp"; then rm -f -- "$tmp"; else mv -f -- "$tmp" "$settings"; fi

md="$config_dir/CLAUDE.md"
[[ -f "$md" ]] || : > "$md"
tmp="$(mktemp "$md.tmp.XXXXXX")"
trap 'rm -f -- "$tmp"' EXIT
# Drop our block, then tidy blank lines: none at the start or end, at most one
# in a row. Without this, each activation left one more blank line where the
# block had been (another writer re-appends its own block after ours).
awk -v b="$begin" -v e="$end" '
  $0 == b { skip = 1 }
  skip { if ($0 == e) skip = 0; next }
  $0 == "" { if (seen) gap = 1; next }
  { if (gap) print ""; gap = 0; seen = 1; print }' "$md" > "$tmp"
{ [[ -s "$tmp" ]] && printf '\n'; printf '%s\n' "$begin"; cat "$src/claude-md.md"; printf '%s\n' "$end"; } >> "$tmp"
if cmp -s -- "$md" "$tmp"; then rm -f -- "$tmp"; else chmod --reference="$md" "$tmp"; mv -f -- "$tmp" "$md"; fi
