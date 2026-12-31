---
name: resume-work
description: 前のセッションの続きを始める。「続き」「再開」「さっきの作業」「<リポジトリ名>の続き」と頼まれたとき、または起動時の[引き継ぎ]に止まったセッションが出ているときに使う。現状ファイル・セッションの記録・会話の記録を読んで、どこから続けるかを短く示す。
---

# 続きを始める

## 1. 何の続きかを決める

- 本人がリポジトリや作業を名指ししたら、それ。
- 名指しが無ければ、起動時の `[引き継ぎ]` に出た現状ファイルと止まったセッションから候補を挙げる。1 つに絞れなければ AskUserQuestion で選んでもらう（推奨を先頭に）。

## 2. 読む（この順に、必要なところまで）

1. 現状ファイル `~/.local/state/claude-handoff/status/<key>/<topic>.md`。`再開手順` に従う。
2. 止まったセッションの記録 `~/.local/state/claude-handoff/sessions/<session_id>.json`：`last_user_prompt`・`last_assistant_text`・`repo.branch`・`repo.dirty`・`updated_at`。
3. 現状ファイルの `updated_at` より後に止まったセッションの進みがあるときだけ、その会話の記録（`transcript_path` の jsonl）の末尾を読む。全文は読まない：
   ```sh
   tail -n 300 "$transcript" | jq -r 'select(.type=="user" or .type=="assistant")
     | [.type, (.message.content | if type=="string" then . else (map(select(.type=="text").text) | join(" ")) end)]
     | select(.[1] != "") | "\(.[0]): \(.[1][0:400])"' | tail -n 40
   ```
   長ければ Haiku のサブエージェントに「最後に何を頼まれ、何が終わり、何が途中か」を 10 行でまとめさせる。
4. 作業ツリーの今：`git -C <worktree> status --short`、`git log --oneline -5`、関係する PR の `gh pr view`。
5. 長い処理：`claude-job ls`、必要なら `claude-job log <name>`。

## 3. 本人に示す（5 行以内）

- どこまで終わっていたか／途中で止まったもの（未 commit の変更、終わらなかった操作）
- 本人の判断待ち（あればモーダルで聞く）
- 次の一手

止まったときに実行中だった操作（push、merge、rebuild、外への送信）は、**結果を確かめてから**やり直す。分からなければやり直さずに本人に聞く。

## 4. 引き継ぐ

- 前のセッションの worktree が残っていれば、そこを使う（新しく作り直さない）。ほかの生きているセッションが同じ worktree を使っていたら、使わずに本人に知らせる。
- 続けると決まったら、現状ファイルの `updated_by` を自分にして書き直す（/checkpoint）。
