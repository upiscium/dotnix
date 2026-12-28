#!/usr/bin/env bash
# Put the "use /resume-work first" line at the top of each status file's body,
# right after the front matter (SAYORI reads the front matter, so it stays as is).
# Whoever wrote the file (Haiku, /checkpoint, a person), the line ends up there
# once: copies elsewhere are dropped, and the file is rewritten only on change
# (keeping its mtime: the start hook lists files by it).
# Usage: handoff-resume-line.sh <status-file>...
set -uo pipefail
line='> 続きを始めるときは、このファイルを直接読み進めず、先に /resume-work を使う（記録の後に本人が済ませた作業を確かめる段があるため）。'
rc=0
for f in "$@"; do
  [[ -f "$f" && ! -L "$f" ]] || continue
  [[ "$(head -n 1 -- "$f")" == "---" ]] || continue
  grep -q '^schema: claude-handoff.status/1$' -- "$f" || continue
  tmp="$(mktemp "$f.XXXXXX")" || { rc=1; continue; }
  LINE="$line" awk '
    $0 == ENVIRON["LINE"] { next }
    fence == 2 && lead { if ($0 == "") next; lead = 0 }
    { print }
    $0 == "---" && fence < 2 { fence++; if (fence == 2) { print ENVIRON["LINE"]; print ""; lead = 1 } }
  ' "$f" > "$tmp" || { rm -f -- "$tmp"; rc=1; continue; }
  if [[ "$(cksum < "$f")" == "$(cksum < "$tmp")" ]]; then rm -f -- "$tmp"
  else chmod --reference="$f" "$tmp"; touch -r "$f" "$tmp"; mv -f -- "$tmp" "$f"; fi
done
exit "$rc"
