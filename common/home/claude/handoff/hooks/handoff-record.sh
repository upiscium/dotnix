#!/usr/bin/env bash
# Claude Code hook (SessionStart, Stop, StopFailure, PreCompact, SessionEnd).
# Writes a mechanical record of this session, no model call, so that a later
# session can tell where an interrupted one stopped:
#   ~/.local/state/claude-handoff/sessions/<session_id>.json
# A session killed by a reboot never runs SessionEnd; its record then keeps
# ended=false while its pid is gone, which is how handoff-start.sh spots it.
# Never blocks the session: every failure exits 0.
set -uo pipefail
trap 'exit 0' ERR

state="${XDG_STATE_HOME:-$HOME/.local/state}/claude-handoff"
input="$(cat)"
sid="$(jq -r '.session_id // empty' <<<"$input")"
[[ "$sid" =~ ^[A-Za-z0-9-]+$ ]] || exit 0
event="$(jq -r '.hook_event_name // empty' <<<"$input")"
cwd="$(jq -r '.cwd // empty' <<<"$input")"
transcript="$(jq -r '.transcript_path // empty' <<<"$input")"
[[ -n "$cwd" ]] || cwd="$PWD"

mkdir -p -- "$state/sessions"
out="$state/sessions/$sid.json"
now="$(date -Iseconds)"

# Repository facts (all optional).
root="" main="" slug="" branch="" head="" dirty=0
if root="$(git -C "$cwd" rev-parse --show-toplevel 2>/dev/null)"; then
  common="$(git -C "$cwd" rev-parse --path-format=absolute --git-common-dir 2>/dev/null || true)"
  main="${common%/.git}"
  url="$(git -C "$cwd" remote get-url origin 2>/dev/null || true)"
  slug="$(sed -E 's#^.*[:/]([^/]+)/([^/]+)$#\1/\2#; s#\.git$##' <<<"$url")"
  [[ -n "$url" ]] || slug="$(basename "$main")"
  branch="$(git -C "$cwd" branch --show-current 2>/dev/null || true)"
  head="$(git -C "$cwd" rev-parse --short HEAD 2>/dev/null || true)"
  dirty="$(git -C "$cwd" status --porcelain 2>/dev/null | wc -l)"
else
  root=""
fi

# Name, pid and Remote Control ID from Claude's own live-session file.
meta='{}'
for f in "$HOME"/.claude/sessions/*.json; do
  [[ -e "$f" ]] || continue
  if [[ "$(jq -r '.sessionId // empty' "$f" 2>/dev/null)" == "$sid" ]]; then
    meta="$(jq -c '{name, pid, kind, bridgeSessionId}' "$f" 2>/dev/null || echo '{}')"
    break
  fi
done

# Last human request and last assistant text, from the end of the transcript.
last='{}'
if [[ -f "$transcript" ]]; then
  last="$(tail -n 400 -- "$transcript" | jq -cs '
    def text: if type == "string" then .
              elif type == "array" then map(select(.type == "text") | .text) | join("\n")
              else "" end;
    {
      user: ([.[] | select(.type == "user" and (.isMeta | not))
                  | .message.content | text | select(length > 0)] | last // ""),
      assistant: ([.[] | select(.type == "assistant")
                       | .message.content | text | select(length > 0)] | last // "")
    }' 2>/dev/null || echo '{}')"
fi

prev='{}'
[[ -f "$out" ]] && prev="$(cat -- "$out")"

tmp="$(mktemp "$out.XXXXXX")"
jq -n \
  --argjson prev "$prev" --argjson meta "$meta" --argjson last "$last" \
  --arg sid "$sid" --arg host "$(hostname)" --arg event "$event" --arg now "$now" \
  --arg cwd "$cwd" --arg transcript "$transcript" \
  --arg root "$root" --arg main "$main" --arg slug "$slug" \
  --arg branch "$branch" --arg head "$head" --argjson dirty "${dirty:-0}" '
  def clip(n): if length > n then .[0:n] + "…" else . end;
  def tail(n): if length > n then "…" + .[length-n:] else . end;
  {
    schema: "claude-handoff.session/1",
    host: $host,
    session_id: $sid,
    name: ($meta.name // $prev.name),
    pid: ($meta.pid // $prev.pid),
    kind: ($meta.kind // $prev.kind),
    bridge_session_id: ($meta.bridgeSessionId // $prev.bridge_session_id),
    cwd: $cwd,
    repo: (if $root == "" then null else
            {slug: $slug, root: $root, main_root: $main, branch: $branch,
             head: $head, dirty: $dirty} end),
    first_seen: ($prev.first_seen // $now),
    updated_at: $now,
    last_event: $event,
    ended: ($event == "SessionEnd"),
    transcript_path: $transcript,
    last_user_prompt: (($last.user // $prev.last_user_prompt // "") | clip(600)),
    last_assistant_text: (($last.assistant // $prev.last_assistant_text // "") | tail(1500))
  }' > "$tmp" && mv -f -- "$tmp" "$out" || rm -f -- "$tmp"

exit 0
