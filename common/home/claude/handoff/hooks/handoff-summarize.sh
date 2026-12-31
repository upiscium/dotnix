#!/usr/bin/env bash
# Writes the status file of one session with Haiku, at a milestone.
# Started detached by handoff-record.sh (a transient systemd --user unit, so it
# outlives the hook and the session). Usage: handoff-summarize.sh <session_id> <reason> <turns>
#
# Reads: the session record, the current status file (if any), git state, and
# the end of the transcript. Writes:
#   ~/.local/state/claude-handoff/status/<key>/<topic>.md   (same format as /checkpoint)
#   ~/.local/state/claude-handoff/summaries/<session_id>.json (when/what was summarized)
# A bad answer from the model is dropped (the old status file stays).
set -uo pipefail

here="$(dirname -- "$(readlink -f -- "$0")")"

sid="${1:?session id}"
reason="${2:-milestone}"
turns="${3:-0}"
[[ "$turns" =~ ^[0-9]+$ ]] || turns=0
[[ "$sid" =~ ^[A-Za-z0-9-]+$ ]] || exit 2
state="${XDG_STATE_HOME:-$HOME/.local/state}/claude-handoff"
rec="$state/sessions/$sid.json"
[[ -f "$rec" ]] || exit 0
mkdir -p -- "$state/summaries" "$state/status"
sumf="$state/summaries/$sid.json"
logf="$state/summaries/$sid.log"
touch -- "$state/summaries/$sid.launched"  # a delayed start counts for the 10 minutes too
exec 2>>"$logf"
log() { echo "$(date -Iseconds) $*" >&2; }

claude="${CLAUDE_HANDOFF_CLAUDE:-claude}"
model="${CLAUDE_HANDOFF_MODEL:-haiku}"

r() { jq -r "$1 // empty" "$rec"; }
transcript="$(r .transcript_path)"
# A delayed start (see handoff-record.sh) may be some turns late: count what is really read.
now_turns="$(r .turns)"
if [[ "$now_turns" =~ ^[0-9]+$ ]] && (( now_turns > turns )); then turns="$now_turns"; fi
now="$(date -Iseconds)"  # before the transcript is read: what comes later is news
cwd="$(r .cwd)"
name="$(r .name)"
slug="$(r .repo.slug)"
root="$(r .repo.root)"
branch="$(r .repo.branch)"
head="$(r .repo.head)"
host="$(hostname)"
[[ -f "$transcript" ]] || { log "no transcript"; exit 0; }

# Where to write: the file this session wrote before, else one it is named in
# (updated_by), else a new topic from the branch or the session name.
clean() { tr 'A-Z' 'a-z' | sed -E 's#[^a-z0-9]+#-#g; s#^-+##; s#-+$##' | cut -c1-40; }
if [[ -n "$slug" ]]; then key="${slug//\//__}"; else key="$(basename -- "${cwd:-unknown}" | clean)"; fi
dir="$state/status/$key"
target="$(jq -r '.status_file // empty' "$sumf" 2>/dev/null || true)"
if [[ -z "$target" || ! -f "$target" ]]; then
  target="$(grep -l -m1 -E "^updated_by: .*$sid" "$dir"/*.md 2>/dev/null | head -1 || true)"
fi
if [[ -z "$target" ]]; then
  topic=""
  case "$branch" in ""|main|master) ;; *) topic="$(printf '%s' "${branch##*/}" | clean)";; esac
  [[ -n "$topic" ]] || topic="$(printf '%s' "$name" | clean)"
  [[ -n "$topic" ]] || topic="session-${sid:0:8}"
  target="$dir/$topic.md"
fi
topic="$(basename -- "$target" .md)"
mkdir -p -- "$dir"

# Material for the model.
current="(まだない)"
[[ -f "$target" ]] && current="$(cat -- "$target")"
gitinfo="(リポジトリではない)"
if [[ -n "$root" && -d "$root" ]]; then
  gitinfo="$(git -C "$root" status -sb 2>/dev/null | head -20; echo '---'; git -C "$root" log --oneline -5 2>/dev/null)"
fi
jobs="$(ls "$state/jobs" 2>/dev/null | sed -n 's/\.json$//p' | head -20 | paste -sd, -)"
digest="$(tail -n 3000 -- "$transcript" | jq -rs -f "$here/handoff-digest.jq" 2>/dev/null | tail -c 60000)"
[[ -n "$digest" ]] || { log "empty digest"; exit 0; }

prompt="$(cat <<EOF
あなたは Claude Code のセッションの記録係です。下の材料から、このセッションの作業の「現状ファイル」を Markdown で書いてください。
次の新しいセッションが、これだけを読んで作業を引き継げるようにします。出力はファイルの中身だけにし、前置き・後書き・コードフェンスは付けないでください。

# 書式（キーと見出しは変えない。全体で 60 行以内）
---
schema: claude-handoff.status/1
repo: ${slug:-null}
topic: ${topic}
host: ${host}
updated_at: ${now}
updated_by: ${sid}（${name:-名前なし}・haiku 要約）
state: <active | waiting_human | waiting_ci | waiting_kagari | blocked | done のどれか>
next_action: "<1 行。次のセッションが最初にやること>"
open_decisions: <下の「未決事項」の項目数>
links:
  - <関係する PR・Issue・文書。URL か owner/repo#N。無ければ links: []>
worktree: <作業している worktree の絶対パス。無ければ null>
branch: ${branch:-null}
jobs: [<関係する claude-job の名前。今ある job: ${jobs:-なし}>]
---

## 状況
いまどこまで進んだか 3〜8 行。本人が決めたことは「本人の決定：」と書く。

## 未決事項
- [ ] 本人が決めること（対象と選択肢）。推奨：<Claude が実際に勧めた案>（理由：<その理由>）
- [ ] 本人が決めること（対象と選択肢）。推奨：なし   ← Claude が勧めた案が材料に無いとき
- [ ] 未確認：確かめていないこと

## 次の一手
1. 次にやること（順番どおり）

## 再開手順
- 読むもの、状態の確かめ方、注意（やってはいけないこと、本人に聞いてからやること）

# 決まり
- 日本語で書く。推測で埋めない。材料に無いことは書かない。
- 秘密（トークン、パスワード、鍵、.env の値）は書かない。
- 経過のログにしない。いまの状態だけを書く。
- 「### 本人」「### 本人の回答」「### 本人（…中継…）」だけが本人の言葉。本人が答えた件、済んだ件は「未決事項」と next_action から外し、決まったことは「状況」に「本人の決定：」と書く。本人が一部だけに答えたら、残りは未決のままにする。
- 推奨と理由は、Claude が会話で実際に勧めたものだけを写す。自分で考えて足さない。無ければ「推奨：なし」。案はあるが理由を言っていなければ「（理由：なし）」。手順や注意、条件だけの文は推奨ではない。
- state は、本人が決めることが「未決事項」に 1 つでも残っていれば waiting_human（ほかの作業が進んでいても）。「未確認」だけなら含めない。
- 本人の承認か操作が要るもの（本番への操作、反映、rebuild、merge、削除、再起動、sudo など）を、「先に実行してよい」「実行してよい」と書かない。何も変えない点検でも、本番に対して本人が行う決まりのものは同じ。次の一手・再開手順には「本人が行う」か「本人に聞いてから」と書く。
- 「今の現状ファイル」と会話の末尾が食い違うときは、会話の末尾を正しいとする。
- 「今の現状ファイル」がセッション自身（/checkpoint）の書いたものなら、まだ正しい内容は残し、古くなったところだけ直す。

# 材料
## 今の現状ファイル
${current}

## git の状態（${root:-なし}、HEAD ${head:-なし}）
${gitinfo}

## 会話の末尾（古い順）
${digest}
EOF
)"

out="$(printf '%s' "$prompt" | (cd -- "$state" && CLAUDE_HANDOFF_SUMMARIZING=1 timeout 240 \
  "$claude" -p --model "$model" --tools "" --setting-sources "" --strict-mcp-config \
  --no-session-persistence --disable-slash-commands 2>&1))" || { log "claude failed: ${out:0:300}"; exit 0; }

# Keep only a well-formed file.
out="$(printf '%s\n' "$out" | sed -e '/^```/d' | sed -n '/^---$/,$p')"
lines="$(printf '%s\n' "$out" | wc -l)"
if ! grep -q '^schema: claude-handoff.status/1$' <<<"$out" \
   || ! grep -q '^## 次の一手' <<<"$out" || (( lines > 90 )); then
  log "rejected answer ($lines lines): ${out:0:300}"; exit 0
fi

# When and by whom is not the model's to say: readers drop a file that looks old.
out="$(NOW="$now" BY="$sid（${name:-名前なし}・haiku 要約）" awk '
  /^---$/ { fence++ }
  fence == 1 && /^updated_at:/ { print "updated_at: " ENVIRON["NOW"]; next }
  fence == 1 && /^updated_by:/ { print "updated_by: " ENVIRON["BY"]; next }
  { print }' <<<"$out")"
tmp="$(mktemp "$target.XXXXXX")"
# The "use /resume-work first" line is the script's to write, not the model's.
printf '%s\n' "$out" > "$tmp" && bash "$here/handoff-resume-line.sh" "$tmp" && mv -f -- "$tmp" "$target"
jq -n --arg at "$now" --arg file "$target" --arg head "$head" --arg branch "$branch" \
  --arg reason "$reason" --arg sid "$sid" --argjson turns "$turns" \
  '{schema: "claude-handoff.summary/1", session_id: $sid, at: $at, reason: $reason, turns: $turns,
    status_file: $file, head: $head, branch: $branch}' > "$sumf.tmp" && mv -f -- "$sumf.tmp" "$sumf"
log "wrote $target ($reason)"
