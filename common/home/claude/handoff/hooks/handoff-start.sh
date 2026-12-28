#!/usr/bin/env bash
# Claude Code SessionStart hook. Records the session (handoff-record.sh), then,
# for a fresh session only, prints a short index that Claude reads as context:
#  - the status files of this repository (or, outside a repository, the most
#    recently updated ones on this host),
#  - sessions in the same repository or folder that stopped without ending
#    (no SessionEnd and no live process: a reboot or a killed service),
#  - other live sessions in the same repository,
#  - background jobs started with claude-job.
# The full text stays in the files; /resume-work reads them on request.
# Never blocks the session: every failure exits 0.
set -uo pipefail
[[ -z "${CLAUDE_HANDOFF_SUMMARIZING:-}" ]] || exit 0
trap 'exit 0' ERR

here="$(dirname -- "$(readlink -f -- "$0")")"
state="${XDG_STATE_HOME:-$HOME/.local/state}/claude-handoff"
input="$(cat)"
bash "$here/handoff-record.sh" <<<"$input" || true

source="$(jq -r '.source // empty' <<<"$input")"
[[ "$source" == "startup" || "$source" == "clear" ]] || exit 0
sid="$(jq -r '.session_id // empty' <<<"$input")"
cwd="$(jq -r '.cwd // empty' <<<"$input")"
[[ -n "$cwd" ]] || cwd="$PWD"

# Let Bash commands in this session know its ID (claude-job records it).
if [[ -n "${CLAUDE_ENV_FILE:-}" && "$sid" =~ ^[A-Za-z0-9-]+$ ]]; then
  echo "export CLAUDE_HANDOFF_SESSION_ID=$sid" >> "$CLAUDE_ENV_FILE"
fi

slug="$(jq -r '.repo.slug // empty' "$state/sessions/$sid.json" 2>/dev/null || true)"
key="${slug//\//__}"

# Housekeeping: forget session records untouched for 30 days.
find "$state/sessions" "$state/summaries" -type f -mtime +30 -delete 2>/dev/null || true

alive() { # pid
  [[ -n "$1" && "$1" != null ]] && [[ -r "/proc/$1/cmdline" ]] \
    && tr '\0' ' ' < "/proc/$1/cmdline" | grep -q claude
}

out=""
add() { out+="$1"$'\n'; }

# Status files.
if [[ -n "$key" ]]; then
  files=$(ls -t "$state/status/$key"/*.md 2>/dev/null | head -5 || true)
  scope="このリポジトリ（$slug）"
else
  files=$(ls -t "$state"/status/*/*.md 2>/dev/null | head -5 || true)
  scope="このホストで最近更新されたもの"
fi
if [[ -n "$files" ]]; then
  # Files written by /checkpoint or by hand get the "use /resume-work first" line too.
  mapfile -t listed <<<"$files"
  bash "$here/handoff-resume-line.sh" "${listed[@]}" || true
  add "現状ファイル（$scope）:"
  while IFS= read -r f; do
    [[ -n "$f" ]] || continue
    fm() { sed -n '2,/^---$/p' "$f" | sed -n "s/^$1:[[:space:]]*//p" | head -1 | tr -d '"'; }
    add "- $f（$(fm updated_at)、状態 $(fm state)）次の一手: $(fm next_action)"
  done <<<"$files"
fi

# Interrupted and concurrent sessions.
interrupted="" concurrent=""
for f in $(ls -t "$state"/sessions/*.json 2>/dev/null | head -50); do
  [[ "$f" == */"$sid.json" ]] && continue
  rec="$(cat -- "$f")" || continue
  [[ "$(jq -r .host <<<"$rec")" == "$(hostname)" ]] || continue
  if [[ -n "$slug" ]]; then
    [[ "$(jq -r '.repo.slug // empty' <<<"$rec")" == "$slug" ]] || continue
  else
    [[ "$(jq -r .cwd <<<"$rec")" == "$cwd" ]] || continue
  fi
  pid="$(jq -r '.pid // empty' <<<"$rec")"
  line="$(jq -r '"- \(.name // .session_id)（\(.updated_at)、\(.repo.branch // .cwd)）最後の依頼: \((.last_user_prompt // "") | gsub("\n"; " ") | .[0:120])"' <<<"$rec")"
  if alive "$pid"; then
    concurrent+="$line"$'\n'
  elif [[ "$(jq -r .ended <<<"$rec")" != true ]] \
       && [[ -n "$(find "$f" -mtime -7 2>/dev/null)" ]]; then
    interrupted+="$line（記録: $f）"$'\n'
  fi
done
[[ -n "$interrupted" ]] && add "終了せずに止まったセッション（再起動などの可能性）:"$'\n'"${interrupted%$'\n'}"
[[ -n "$concurrent" ]] && add "同じ場所で動いているほかのセッション（同じ作業ツリーを書き換えないこと）:"$'\n'"${concurrent%$'\n'}"

# Background jobs.
jobs=$(ls -t "$state"/jobs/*.json 2>/dev/null | head -5 || true)
if [[ -n "$jobs" ]]; then
  add "claude-job の処理（詳しくは claude-job ls）:"
  while IFS= read -r f; do
    [[ -n "$f" ]] || continue
    add "$(jq -r '"- \(.name)：\(.result // "running")（\(.started_at)）\(.cwd)"' "$f" 2>/dev/null)"
  done <<<"$jobs"
fi

if [[ -n "$out" ]]; then
  printf '[引き継ぎ] 前のセッションの記録があります。続きを頼まれたら、現状ファイルを直接開く前に、先に /resume-work を使う（記録の後に本人が済ませた作業を確かめる段があるため）。\n%s' "$out"
fi
exit 0
