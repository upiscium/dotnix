# Claude Code セッションの引き継ぎ（設計）

2026-12-23。Remote Control のセッションを再起動の後も持ち越す運用をやめる。代わりに、**セッションは使い捨てにして、文脈はセッションの外に置く**。ホストやサービスがいつ再起動しても、本人が指示した時点で新しいセッションを立てれば、数分で続きから作業できる状態にする（PARALLAX の引き継ぎ文書と同じ形を、全リポジトリで自動化する）。

## 決めること（推奨と、選んだときの結果）

| # | 決めること | 推奨 | ほかの選択肢と結果 |
|---|---|---|---|
| D1 | 自動再接続（`--session-id` での付け直し）を外すか | **外す**。サーバーは「新しいセッションを立てる場所」だけにする。付け直しの失敗、控えが空で上書きされる問題、付け直しの間に新しいセッションを始められない問題が、まとめてなくなる | **直して残す**：1 フォルダに 1 つの制約があるので、付け直すにはサーバーを止めるか、別のフォルダで動かすしかない。どちらでも新しいセッションを立てられない時間ができる。動いていたターンはどのみち失われる。**今のまま**：12/23 と同じ失敗が続く |
| D2 | 現状ファイルの置き場所 | **ホストのローカル** `~/.local/state/claude-handoff/status/<owner__repo>/<topic>.md`。毎回自由に書ける。commit も push も承認もいらない。ブランチ同士でぶつからない | **リポジトリに commit**（`docs/status.md` など）：どのホストからも読めて版も残る。ただし区切りのたびに commit と push（＝本人の承認）がいる。並行するブランチで衝突する。main に入るまでほかのホストから見えない。**GitHub の Issue**（リポジトリごとの「現状」Issue）：どこからでも読め、SAYORI の GitHub の収集にも乗る。ただし hook からの書き込みが重く、ネットワークが要り、Issue の一覧が散らかる |
| D3 | 落ちる前に書けない分をどう補うか | **2 段にする**。(1) hook がターンごとに機械的な記録を書く（モデルを呼ばない、0.1 秒程度）。(2) 中身のある文章は、区切りでセッションが `/checkpoint` で書く。落ちた場合は、**次のセッションが会話の記録（transcript、ディスクに残る）の末尾を読んで補う** | **Stop hook で毎回 Haiku に要約させる**：落ちても最新の文章が残る。ただしターンごとに利用量がかかる（週の利用枠に当たったことがある）。**Stop hook でセッション自身に書かせる**（止めて書かせる）：主モデルの利用量がかかり、毎ターンの応答に雑音が入る |
| D4 | rebuild で Remote Control のサービスを再起動するか | **しない**（`restartIfChanged = false`）。rebuild で全セッションが切れることがなくなる | **今までどおり再起動する**：rebuild のたびに、そのホストの全セッションが切れる。その代わり、Claude Code の更新はすぐに反映される（推奨案では、次の再起動か手で restart したときに反映） |
| D5 | 長い処理・定期チェック | **長い処理は `claude-job`**（ユーザーの systemd の一時的な unit。セッションやサービスが止まっても続く）。**定期の確認はセッションに持たせない**：dotnix の timer か、HIBIKI・SAYORI に載せる | **セッションの中で動かす**（`&`、`/loop`、Monitor）：サービスの再起動で一緒に止まる。**クラウドの定期タスク**：ホストに関係なく動くが、LAN に届かない（LAN 優先に合わない）。GitHub だけを見る確認なら使える |
| D6 | 1 つのフォルダやリポジトリを複数のセッションが使う場合 | **決まりと警告**：共有フォルダ（`~/Documents/Programs`）でリポジトリを書き換えるときは、セッションごとに `git worktree` を作る。起動時に、同じリポジトリで生きているセッションを知らせる。現状ファイルは作業の流れ（topic）ごとに分ける | **リポジトリごとの Remote Control（`--spawn worktree`）を戻す**：分離は自動になるが、サービスとフォルダの数だけ「付け直しで塞がる」場所が増える（12/23 に外したばかり）。**ロックで排他にする**：確実だが、落ちたセッションのロックが残って新しいセッションが止まる |
| D7 | SAYORI から読むか | **形式だけ今そろえる**（YAML の前置き＋決まった見出し、JSON の記録）。読み取りは SAYORI の「返事待ちの知らせ」の設計で、まず caspar の分から入れる | **今すぐ SAYORI に入れる**：SAYORI 側の設計が要る。balthazar・melchior は caspar から SSH が通らない（鍵が未登録）ので、ほかのホストの分は読めない |

## 方式の比較（再起動をまたいで続ける手段）

| 方式 | 再起動の後 | 本人の手間 | 保守 | 判定 |
|---|---|---|---|---|
| Remote Control の付け直し（今の仕組み） | 同じセッションに戻れる…はずだが、1 フォルダ 1 つの制約で必ず失敗。走っていたターンは消える | 失敗したら手で付け直し（信頼の確認で止まる） | 大（控え・付け直し・時刻の調整） | やめる |
| **使い捨て＋外の文脈（推奨）** | 新しいセッションが現状ファイル・記録・会話の記録から再開 | 新しいセッションで「〇〇の続き」と言うだけ | 小（hook 2 つ、skill 2 つ、スクリプト 1 つ） | 採用 |
| クラウドのセッション（claude.ai/code のクラウド環境） | ホストに関係なく続く | なし | 小 | LAN・ホストのファイルに届かない。GitHub だけの作業なら併用できる |
| tmux＋SSH で `claude --resume` | 会話はそのまま戻る | 端末と SSH が要る（スマホから不便） | 小 | 窓口が増える。補助としてだけ |
| KAGARI に Issue で渡す | KAGARI が続きを実行 | Issue を書く（設計セッションが書く） | 既存 | 仕様が決まった作業は今どおりこちら |
| メモリに進み具合を書く（今の実態） | 次のセッションが毎回全部読む | なし | 小 | ホストと cwd ごとに分かれる。肥大する（sayori-project.md は 50KB）。決定はメモリ、進み具合は現状ファイル、に分ける |

## 構成

```
claude.ai/code ──▶ Remote Control サーバー（各ホストの Programs など。付け直しはしない）
                     │ 新しいセッション
                     ▼
              セッション（使い捨て）
   SessionStart ─▶ handoff-start  ─▶ 目次を表示（現状ファイル・止まったセッション・同居セッション・job）
   Stop / StopFailure / PreCompact / SessionEnd ─▶ handoff-record ─▶ sessions/<id>.json
   区切り ─▶ /checkpoint ─▶ status/<owner__repo>/<topic>.md
   「続き」 ─▶ /resume-work ─▶ 現状ファイル＋記録＋transcript の末尾
   長い処理 ─▶ claude-job ─▶ systemd --user の unit、jobs/<name>.json
```

置き場所はすべて `~/.local/state/claude-handoff/`（ホストごと、commit しない）。

| 置き場所 | 書く人 | いつ | 中身 |
|---|---|---|---|
| `status/<owner__repo>/<topic>.md` | セッション（`/checkpoint`） | 区切り | 状況・未決事項・次の一手・再開手順 |
| `sessions/<session_id>.json` | hook（モデルなし） | ターンの終わり、圧縮の前、終了 | ホスト、名前、pid、cwd、ブランチ、未 commit の数、最後の依頼、最後の応答の末尾、transcript の場所、`ended` |
| `jobs/<name>.json`・`.log` | `claude-job` | 開始と終了 | コマンド、cwd、開始・終了、結果 |

「止まったセッション」の見分け方：`ended` が false のまま、pid のプロセスが無い。再起動で落ちたセッションは SessionEnd を通らないので、こうなる。

### 起動時の目次

SessionStart（新規と `/clear` のときだけ）で、次を数行で表示する。中身は読みに行かない（利用量を増やさない）。

- このリポジトリの現状ファイル（リポジトリの外なら、このホストで最近更新された 5 件）：更新時刻、状態、次の一手
- 同じリポジトリ（またはフォルダ）で止まったセッション（7 日以内）
- 同じリポジトリで生きているほかのセッション
- `claude-job` の処理

### 区切りの決まり（CLAUDE.md に入れる）

PR を出した・merge した・設計を決めた・本人の判断待ちになった・長い処理を始めた、のときに `/checkpoint`。全文の書き直しで 60 行以内。経過のログは書かず、PR・Issue・設計文書へのリンクにする。

## 現状ファイルの形式（SAYORI から読む）

```markdown
---
schema: claude-handoff.status/1
repo: upiscium/SAYORI
topic: inbox-muse
host: caspar
updated_at: 2026-12-23T10:00:00+09:00
updated_by: <session_id>（<セッション名>）
state: waiting_human   # active | waiting_human | waiting_ci | waiting_kagari | blocked | done
next_action: "1 行"
open_decisions: 2
links: [upiscium/SAYORI#78]
worktree: null
branch: null
jobs: []
---
## 状況
## 未決事項
## 次の一手
## 再開手順
```

SAYORI は前置きだけを読めば、受信箱に「本人の判断待ち（`state: waiting_human`、`open_decisions`）」と「止まったまま（`sessions/*.json` の `ended: false` でプロセスが無い）」を出せる。予定している「返事待ちの知らせ」（`~/.claude/sessions/<pid>.json` の status を読む）と同じホスト、同じ読み方で足せる。本文の見出しは人が読むため。`schema` の版で、後から形式を変えられる。

## 自動再接続を外す影響

- 再起動で、そのとき動いていたセッションは戻らない（今も実際は戻っていない）。走っていたターンは今と同じく失われる。続きは新しいセッションで `/resume-work`。
- claude.ai の一覧に、落ちたセッションが offline のまま残る。手で archive する。
- `~/.local/state/claude-rc/*.tsv` は使わなくなる（起動時に消す）。
- rebuild で Remote Control を再起動しない（D4）。そのため、Claude Code やこのモジュールの変更は、ホストの再起動か `sudo systemctl restart claude-rc-<name>` で反映する。restart すると、そのホストのそのフォルダのセッションはすべて切れる。
- 起動の前に、フォルダを `~/.claude.json` で「信頼済み」にする。balthazar のように信頼の確認で止まることがなくなる（ホームディレクトリは Claude Code が信頼を保存しないので、並べない）。
- `users.users.upiscium.linger = true`。ユーザーの systemd が常駐して、`claude-job` が使える（caspar はすでに on）。

## この PR の中身

- `module/host/claude-remote-control.nix`：付け直し・控え・定期の控えを削除。信頼の事前設定、`restartIfChanged = false`、`Restart = always`、セッションから `systemd --user` に届く環境変数、linger。
- `module/home/claude-handoff.nix`（新規）：hook・skill・CLAUDE.md の決まりを `~/.claude` に入れる（設定ファイルは本人の分を残して、自分の項目だけを差し替え）。`claude-job` を入れる。caspar・melchior・balthazar のホームで読み込む。
- `common/home/claude/handoff/`：hook 2 つ、skill 2 つ（`checkpoint`、`resume-work`）、`claude-job`、CLAUDE.md の決まり、この文書。

## 確かめたこと（caspar、2026-12-23）

- 3 台の nixos と home の評価が通る。caspar・melchior の home はビルドできた。
- hook（生成されたラッパー経由、環境変数なし）：記録の作成、セッション名・pid・Remote Control の ID の取得、止まったセッションと同居セッションの表示。0.1 秒以内。
- `claude-job`：Remote Control から起動したこのセッションから、ユーザーの systemd で動き、結果（`exit-code:3`、`success:0`）が記録に残る。
- 設定ファイルへの書き込み：2 回入れても重ならない。ほかのキーは変わらない。

## 確かめていないこと（反映の後に見る）

- claude.ai から始めたセッションで、SessionStart の出力が文脈に入るか。`CLAUDE_ENV_FILE` が渡るか。
- worktree の中のフォルダが、親の信頼を引き継ぐか。
- balthazar で 12/23 に信頼の確認で止まったフォルダが、事前設定で止まらなくなるか（止まったフォルダの名前は未確認）。
- balthazar・melchior の linger と `claude-job`。

## 反映の順（本人が行う。この PR では rebuild しない。dotnix の main を直接読むホストなので、lock の更新は要らない）

1. この PR を merge する。
2. 各ホストで rebuild する。home の部分（hook・skill・`claude-job`）はすぐ効き、次に立てるセッションから使える。Remote Control のサービスは、切り替えのときに**新しい**定義の `restartIfChanged` が読まれるので、最初の rebuild でも再起動しない（nixpkgs の switch-to-configuration-ng で確認）。動いているセッションは切れない。
3. 古いサービス（付け直しのある版）は、次のホストの再起動か手での restart まで動き続ける。区切りのよいときに `sudo systemctl restart claude-rc-<name>` で切り替える（そのフォルダのセッションはすべて切れる）。
4. 新しいセッションで `[引き継ぎ]` が出ること、`/checkpoint` で現状ファイルができることを確かめる。
