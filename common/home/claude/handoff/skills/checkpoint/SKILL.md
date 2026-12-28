---
name: checkpoint
description: 作業の区切りで、リポジトリの現状ファイル（状況・未決事項・次の一手・再開手順）を書き直す。PR を出した・merge した・設計を決めた・本人の判断待ちになった・長い処理を始めた・区切りがついた、のときに使う。「現状を残して」「チェックポイント」と頼まれたときも。
---

# 現状ファイルを書く

セッションはいつ落ちるか分からない（ホストの再起動、サービスの再起動）。落ちたセッションは最後に何も書けないので、ここに書いておく。

ふだんは節目（commit・merge、10 ターンごと、圧縮の前、終了）で hook が Haiku に書き直させる（`updated_by` が「haiku 要約」）。このスキルは、git が動かない区切り（設計を決めた、本人の判断待ちになった、長い処理を始めた）ですぐ確実に残したいとき、または本人に頼まれたときに使う。Haiku の要約は次の回にこのファイルを土台にする。次のセッションは、これと、機械的に残る記録（`~/.local/state/claude-handoff/sessions/<id>.json`）と、会話の記録（transcript）から再開する。

## 置き場所

`~/.local/state/claude-handoff/status/<key>/<topic>.md`

- `<key>`：リポジトリなら `owner__repo`（例 `upiscium__SAYORI`）。リポジトリでない場所なら、そのフォルダ名。
- `<topic>`：作業の流れの短い名前（英小文字・数字・`-`。例 `inbox-muse`、`rc-handoff`）。**1 つのリポジトリで並行する作業は別の topic にする**。ほかのセッションの topic のファイルは書き換えない（読むのはよい）。
- 終わった作業は `state: done` にして残す（30 日後に消してよい）。

## 書式（SAYORI が読む。キーと見出しは変えない）

```markdown
---
schema: claude-handoff.status/1
repo: upiscium/SAYORI          # リポジトリでなければ null
topic: inbox-muse
host: caspar
updated_at: 2026-12-23T10:00:00+09:00
updated_by: <session_id>（<セッション名>）
state: active                  # active | waiting_human | waiting_ci | waiting_kagari | blocked | done
next_action: "1 行。次のセッションが最初にやること"
open_decisions: 2              # 下の「未決事項」の数
links:                         # 関係する PR・Issue・文書（URL か owner/repo#N）
  - upiscium/SAYORI#78
worktree: /home/upiscium/Documents/Programs/SAYORI.worktrees/inbox-muse   # 無ければ null
branch: docs/task-candidates-design                                        # 無ければ null
jobs: []                       # claude-job の名前
---
> 続きを始めるときは、このファイルを直接読み進めず、先に /resume-work を使う（記録の後に本人が済ませた作業を確かめる段があるため）。

## 状況
いまどこまで進んだか。3〜8 行。決まったことは「本人の決定：」と書く。

## 未決事項
- [ ] 本人が決めること。対象（PR・Issue 番号）と選択肢。推奨：A（理由：1 文）
- [ ] 本人が決めること。推奨：なし
- [ ] 未確認：確かめていないこと。

## 次の一手
1. 次にやること（順番どおり）。

## 再開手順
- 読むもの（設計文書、PR、Issue）
- 状態の確かめ方（`git -C <worktree> status`、`gh pr view N`、`claude-job ls`）
- 注意（やってはいけないこと、本人に聞いてからやること）
```

## 手順

1. 既存のファイルがあれば読み、全体を書き直す（追記で伸ばさない。履歴は git・PR・Issue にある）。全体で 60 行以内。
2. 本人が決めることには、本人に実際に伝えた推奨と理由を書く（SAYORI の朝のまとめに、そのまま出る）。伝えていなければ「推奨：なし」。本人が決めることが 1 つでも残っていれば `state: waiting_human`（ほかの作業が進んでいても）。本人が答えた件、済んだ件は、未決事項から外す。
3. `updated_at` は `date -Iseconds` の値。`updated_by` は環境変数 `CLAUDE_HANDOFF_SESSION_ID`。
4. 書き込みは一時ファイルに書いて `mv` で置き換える。
   前置きの直後の「先に /resume-work を使う」の 1 行は消さない。消えていても、次のセッションの起動時に hook が書き戻す。
5. 本人には「現状を <パス> に残しました」と 1 行だけ伝える。

## 書かないもの

- 秘密（トークン、パスワード、合言葉、`*.env` の値）。
- 経過のログ。決定の記録は PR・Issue・設計文書に書き、ここにはそのリンクを置く。
- メモリ（`~/.claude/projects/*/memory/`）に入れるべき長く使う事実。メモリには進み具合を書かず、ここに書く。
