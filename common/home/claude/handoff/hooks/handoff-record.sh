#!/usr/bin/env bash
# Claude Code hook (SessionStart, Stop, StopFailure, PreCompact, SessionEnd).
# Writes a mechanical record of this session, no model call, so that a later
# session can tell where an interrupted one stopped:
#   ~/.local/state/claude-handoff/sessions/<session_id>.json
# A session killed by a reboot never runs SessionEnd; its record then keeps
# ended=false while its pid is gone, which is how handoff-start.sh spots it.
# At a milestone it also starts handoff-summarize.sh in the background, which
# has Haiku rewrite the status file (see maybe_summarize below).
# Never blocks the session: every failure exits 0.
set -uo pipefail
trap 'exit 0' ERR
# The summarizer's own `claude -p` loads no settings, but never recurse anyway.
[[ -z "${CLAUDE_HANDOFF_SUMMARIZING:-}" ]] || exit 0
here="$(dirname -- "${BASH_SOURCE[0]}")"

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

# Last request of the owner and last assistant text, from the end of the transcript.
# The request is the newer of what the owner typed and what another session passed
# on in their own words (handoff-owner.jq, as for the summary); null when neither is
# there, so the one recorded before stays.
last='{}'
if [[ -f "$transcript" ]]; then
  last="$(tail -n 400 -- "$transcript" | jq -cs -L "$here" '
    include "handoff-owner";
    tool_names as $tools
    | {
        user: ([.[] | user_items($tools) | owner_request] | last),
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
  --arg branch "$branch" --arg head "$head" --argjson dirty "${dirty:-0}" -L "$here" '
  include "handoff-owner";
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
    turns: (($prev.turns // 0) + (if $event == "Stop" then 1 else 0 end)),
    updated_at: $now,
    last_event: $event,
    ended: ($event == "SessionEnd"),
    transcript_path: $transcript,
    # A notice recorded by an older version is no request of the owner: not kept.
    last_user_prompt: (($last.user // ($prev.last_user_prompt // "" | select(typed_by_owner)) // "")
                       | clip(600)),
    last_assistant_text: (($last.assistant // $prev.last_assistant_text // "") | tail(1500))
  }' > "$tmp" && mv -f -- "$tmp" "$out" || rm -f -- "$tmp"

# Milestones: Haiku rewrites the status file in the background.
#  - PreCompact / SessionEnd: if anything happened since the last summary.
#  - Stop: the branch or HEAD moved (commit, merge, new worktree), something was
#    committed or merged in any folder or the owner answered (handoff-milestone.jq:
#    a session in a shared folder has no HEAD of its own), or CLAUDE_HANDOFF_EVERY
#    turns (default 10) passed.
# Not before CLAUDE_HANDOFF_MIN_TURNS turns (default 3: skips one-off questions),
# and at most once per 10 minutes, except PreCompact and SessionEnd. A milestone
# within those minutes is summarized when they are over: the session may be idle then.
newer_milestone() { # summary record
  local at seen
  at="$(tail -n 1500 -- "$transcript" 2>/dev/null | jq -rs -f "$here/handoff-milestone.jq" 2>/dev/null)"
  [[ -n "$at" ]] || return 1
  seen="$(jq -r '.at // empty' "$1" 2>/dev/null || true)"
  [[ -z "$seen" ]] || (( $(date -d "$at" +%s) > $(date -d "$seen" +%s) ))
}

maybe_summarize() {
  [[ "${CLAUDE_HANDOFF_AUTO:-1}" == 1 ]] || return 0
  local sumd="$state/summaries" turns s_turns s_head s_branch launched due=""
  mkdir -p -- "$sumd"
  turns="$(jq -r '.turns // 0' "$out")"
  (( turns >= ${CLAUDE_HANDOFF_MIN_TURNS:-3} )) || return 0
  s_turns="$(jq -r '.turns // 0' "$sumd/$sid.json" 2>/dev/null || echo 0)"
  s_head="$(jq -r '.head // ""' "$sumd/$sid.json" 2>/dev/null || true)"
  s_branch="$(jq -r '.branch // ""' "$sumd/$sid.json" 2>/dev/null || true)"
  (( turns > s_turns )) || [[ "$event" == PreCompact ]] || return 0
  case "$event" in
    PreCompact|SessionEnd) due="$event" ;;
    Stop)
      if [[ -n "$head" && ( "$head" != "$s_head" || "$branch" != "$s_branch" ) ]]; then due="git"
      elif newer_milestone "$sumd/$sid.json"; then due="milestone"
      elif (( turns - s_turns >= ${CLAUDE_HANDOFF_EVERY:-10} )); then due="turns"; fi ;;
  esac
  [[ -n "$due" ]] || return 0
  local unit="claude-handoff-sum-${sid:0:8}" later=()
  if [[ "$event" == Stop && -n "$(find "$sumd/$sid.launched" -mmin -10 2>/dev/null)" ]]; then
    unit="claude-handoff-later-${sid:0:8}" later=(--on-active=10min)
  else
    touch -- "$sumd/$sid.launched"
  fi
  local cmd=(bash "$here/handoff-summarize.sh" "$sid" "$due" "$turns")
  export XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
  export DBUS_SESSION_BUS_ADDRESS="${DBUS_SESSION_BUS_ADDRESS:-unix:path=$XDG_RUNTIME_DIR/bus}"
  # One unit per session: a summary still running (or already set for later) makes
  # this a no-op.
  systemd-run --user --quiet --collect --unit="$unit" "${later[@]}" \
      --setenv=PATH="$PATH" --setenv=HOME="$HOME" \
      ${XDG_STATE_HOME:+--setenv=XDG_STATE_HOME="$XDG_STATE_HOME"} \
      ${CLAUDE_HANDOFF_CLAUDE:+--setenv=CLAUDE_HANDOFF_CLAUDE="$CLAUDE_HANDOFF_CLAUDE"} \
      ${CLAUDE_HANDOFF_MODEL:+--setenv=CLAUDE_HANDOFF_MODEL="$CLAUDE_HANDOFF_MODEL"} \
      "${cmd[@]}" >/dev/null 2>&1 \
    || [[ -n "${later[*]}" ]] || setsid -f "${cmd[@]}" </dev/null >/dev/null 2>&1 || true
}
maybe_summarize

exit 0
