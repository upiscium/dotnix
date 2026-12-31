# Claude Code セッションの引き継ぎ（設計）

2026-12-23。Remote Control のセッションを再起動の後も持ち越す運用をやめる。代わりに、**セッションは使い捨てにして、文脈はセッションの外に置く**。ホストやサービスがいつ再起動しても、本人が指示した時点で新しいセッションを立てれば、数分で続きから作業できる状態にする（PARALLAX の引き継ぎ文書と同じ形を、全リポジトリで自動化する）。

## 決めること（推奨と、選んだときの結果）

本人の決定（2026-12-23）：D1・D2・D4・D5・D6・D7 は推奨どおり。D3 は「基本は hook、節目で Haiku が要約」（下の表は決定に合わせて直してある）。

| # | 決めること | 推奨 | ほかの選択肢と結果 |
|---|---|---|---|
| D1 | 自動再接続（`--session-id` での付け直し）を外すか | **外す**。サーバーは「新しいセッションを立てる場所」だけにする。付け直しの失敗、控えが空で上書きされる問題、付け直しの間に新しいセッションを始められない問題が、まとめてなくなる | **直して残す**：1 フォルダに 1 つの制約があるので、付け直すにはサーバーを止めるか、別のフォルダで動かすしかない。どちらでも新しいセッションを立てられない時間ができる。動いていたターンはどのみち失われる。**今のまま**：12/23 と同じ失敗が続く |
| D2 | 現状ファイルの置き場所 | **ホストのローカル** `~/.local/state/claude-handoff/status/<owner__repo>/<topic>.md`。毎回自由に書ける。commit も push も承認もいらない。ブランチ同士でぶつからない | **リポジトリに commit**（`docs/status.md` など）：どのホストからも読めて版も残る。ただし区切りのたびに commit と push（＝本人の承認）がいる。並行するブランチで衝突する。main に入るまでほかのホストから見えない。**GitHub の Issue**（リポジトリごとの「現状」Issue）：どこからでも読め、SAYORI の GitHub の収集にも乗る。ただし hook からの書き込みが重く、ネットワークが要り、Issue の一覧が散らかる |
| D3 | 落ちる前に書けない分をどう補うか | **本人の決定（2026-12-23）：基本は hook、節目で Haiku が要約する**。(1) hook がターンごとに機械的な記録を書く（モデルを呼ばない、0.1 秒程度）。(2) **節目**（ブランチか HEAD が動いた、どこかのフォルダで commit・merge・PR の操作をした、本人が答えた、10 ターンごと、圧縮の前、終了）で、hook が Haiku の要約を裏で起動し、現状ファイルを書き直す（1 回 20 秒ほど、セッションは待たない。1 セッションにつき 10 分に 1 回まで。10 分以内に次の節目が来たら、捨てずに 10 分後に 1 回だけ起動する。3 ターン未満の一回きりの質問では動かない）。(3) セッションが自分で `/checkpoint` を書いてもよい（Haiku は次の要約でそれを土台にする）。最後の節目から落ちるまでの分は、次のセッションが transcript の末尾を読んで補う | **hook だけ＋`/checkpoint`**（当初の推奨）：利用量はほぼ増えないが、セッションが `/checkpoint` を忘れると文章が残らない。**Stop hook で毎ターン Haiku**：常に最新だが、ターンごとに利用量がかかる（週の利用枠に当たったことがある）。**Stop hook でセッション自身に書かせる**：主モデルの利用量がかかり、毎ターンの応答に雑音が入る |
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
        └ 節目なら（裏で）─▶ handoff-summarize（Haiku）─▶ status/<owner__repo>/<topic>.md
   区切り（任意） ─▶ /checkpoint ─▶ status/<owner__repo>/<topic>.md
   「続き」 ─▶ /resume-work ─▶ 現状ファイル＋記録＋transcript の末尾
   長い処理 ─▶ claude-job ─▶ systemd --user の unit、jobs/<name>.json
```

置き場所はすべて `~/.local/state/claude-handoff/`（ホストごと、commit しない）。

| 置き場所 | 書く人 | いつ | 中身 |
|---|---|---|---|
| `status/<owner__repo>/<topic>.md` | Haiku の要約（hook が起動）、またはセッション（`/checkpoint`） | 節目・区切り | 状況・未決事項・次の一手・再開手順 |
| `summaries/<session_id>.json`・`.log` | Haiku の要約 | 要約のたび | どのファイルに、いつ、何ターン目、どの HEAD で書いたか。失敗の理由 |
| `sessions/<session_id>.json` | hook（モデルなし） | ターンの終わり、圧縮の前、終了 | ホスト、名前、pid、cwd、ブランチ、未 commit の数、最後の依頼、最後の応答の末尾、transcript の場所、`ended` |
| `jobs/<name>.json`・`.log` | `claude-job` | 開始と終了 | コマンド、cwd、開始・終了、結果 |

「止まったセッション」の見分け方：`ended` が false のまま、pid のプロセスが無い。再起動で落ちたセッションは SessionEnd を通らないので、こうなる。

### 起動時の目次

SessionStart（新規と `/clear` のときだけ）で、次を数行で表示する。中身は読みに行かない（利用量を増やさない）。

- このリポジトリの現状ファイル（リポジトリの外なら、このホストで最近更新された 5 件）：更新時刻、状態、次の一手
- 同じリポジトリ（またはフォルダ）で止まったセッション（7 日以内）
- 同じリポジトリで生きているほかのセッション
- `claude-job` の処理

先頭の行で、続きを頼まれたら現状ファイルを直接開く前に `/resume-work` を使うよう示す。12/28 の試しで、新しいセッションが現状ファイルを直接読み進め、本人の作業を確かめる段を飛ばしたため。

### 「先に /resume-work」の 1 行（`hooks/handoff-resume-line.sh`）

現状ファイルの前置き（SAYORI が読む）の直後に、「このファイルを直接読み進めず、先に /resume-work を使う」の 1 行を置く。モデルに任せず、スクリプトが入れる。

- Haiku の要約：書いた結果を置き換える前に入れる。
- `/checkpoint` や手で書いたファイル：次のセッションの起動時に、目次に出すファイルへ入れる。
- 何度通しても 1 行だけ。ほかの場所にある同じ行は消す。中身が変わらないときは書き直さず、変えるときも更新時刻は元のまま（目次が更新時刻で並べるため）。前置きには触れない。

### 区切りの決まり（CLAUDE.md に入れる）

現状ファイルはふだん Haiku の要約が書く（セッションは何もしなくてよい）。git が動かない区切り（設計を決めた、本人の判断待ちになった、長い処理を始めた）で、すぐ残したいときだけ `/checkpoint` を使う。どちらも全文の書き直しで 60 行以内。経過のログは書かず、PR・Issue・設計文書へのリンクにする。

### Haiku の要約（`hooks/handoff-summarize.sh`）

- 起動：`handoff-record` が節目を見つけたら、`systemd-run --user` の一時 unit（`claude-handoff-sum-<id の先頭 8 文字>`）で起動する。セッションやサービスが止まっても最後まで書く。同じセッションの要約が動いていれば二重に起動しない。
- 材料：今の現状ファイル、git の状態（`status -sb`、`log -5`）、transcript の末尾（`hooks/handoff-digest.jq` で文にする。60KB まで）。本人の発言、Claude の文、tool の名前と結果の先頭 240 字。次の 2 つは切らずに本人の言葉として残す。
  - AskUserQuestion の回答。
  - ほかのセッションから中継された本人の言葉（行頭の `<cited … author="user">`）。中継した側の文や質問は「本人の言葉ではない」と付ける。どちらも複数行のまま残し、続いた 2 つを 1 つにつなげない。字下げされた同じ形の文と、ほかの道具の結果にある同じ形の文は拾わない。
- 誰の言葉かの見分け方は `hooks/handoff-owner.jq` の 1 か所にまとめ、要約の材料（`handoff-digest.jq`）と記録の `last_user_prompt`（`handoff-record.sh`）が同じ規則を使う。
- `last_user_prompt`：本人が打った文と、中継された本人の言葉のうち新しい方。通知や system-reminder、中継したセッションの文は入れない。末尾に本人の言葉が無ければ前の値を残す（前の値が通知の文なら残さない）。
- 本人の承認か操作が要るもの（本番への操作、反映、merge、削除、再起動、sudo など）を「先に実行してよい」と書かず、「本人が行う」か「本人に聞いてから」と書くよう指示する。指示なので、必ず守られる保証はない。
- 節目の見つけ方：HEAD の動きに加えて、transcript を `hooks/handoff-milestone.jq` で見る（`git commit`・`git merge`・`gh pr create/merge/ready/close`、本人の回答）。cwd がリポジトリでないセッション（共有フォルダ）は HEAD が無いため、これが無いと 10 ターンごとにしか書き直されない。
- 未決事項の書式：本人が決めることごとに「推奨：<案>（理由：<理由>）」。Claude が会話で実際に勧めたものだけを写し、無ければ「推奨：なし」。1 つでも残れば `state: waiting_human`。
- `updated_at` と `updated_by` はスクリプトが上書きする（モデルが古い時刻を写すことがあるため）。
- 限界：本人が端末でした操作は、会話か中継に出てこない限り反映されない。その件は「未確認」のまま残る。そのため `/resume-work` は、現状ファイルにある本人の作業を残りとして示す前に、済んだかを読み取りで確かめ、判別できないものは「未確認」として、残りの作業を出す前に 1 回だけまとめて本人に聞く。別々の作業を 1 つの問いにまとめず、5 件以上の形で選ばれなかったものと、1 回に聞ける 16 件を超えた分は「未確認」のまま残し、残りの作業とは別の一覧で必ず示す（12/27 の試しで、本人が端末で済ませた作業が残りに並んだため）。
- 使用量：節目が増えるぶん、要約の回数は増える（上限は 1 セッションにつき 10 分に 1 回）。増え方は未計測。
- 呼び方：`claude -p --model haiku --tools "" --setting-sources "" --strict-mcp-config --no-session-persistence`。tool も hook も MCP も読み込まない。認証はふだんのログイン（OAuth）のまま。念のため `CLAUDE_HANDOFF_SUMMARIZING=1` で hook を素通りにする。
- 書き先：このセッションが前に書いたファイル → `updated_by` にこのセッションがあるファイル → ブランチ名（main 以外）→ セッション名、の順に決める。
- 形の確かめ：`schema` の行と「次の一手」の見出しがあり、90 行以内のときだけ置き換える。だめなら前のファイルを残し、`summaries/<id>.log` に理由を書く。
- 調整（環境変数）：`CLAUDE_HANDOFF_AUTO=0` で止める。`CLAUDE_HANDOFF_EVERY`（既定 10 ターン）、`CLAUDE_HANDOFF_MIN_TURNS`（既定 3）、`CLAUDE_HANDOFF_MODEL`（既定 haiku）。
- 利用量の目安：1 回 20〜70 秒、入力は数万トークン。1 セッションで数回から十数回（12/27 に節目を増やす前の値。増やした後は未計測）。

### CLAUDE.md の決まりの入れ方（`apply.sh`）

前の版の決まりを取り除いてから、末尾に入れ直す。取り除いた後に、空行を整える（先頭と末尾の空行は消し、続く空行は 1 つにする）。前は、ほかの書き手が自分の決まりを後から入れ直すため、反映のたびに空行が 1 つずつ増えていた。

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
> 続きを始めるときは、このファイルを直接読み進めず、先に /resume-work を使う（記録の後に本人が済ませた作業を確かめる段があるため）。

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
- `common/home/claude/handoff/`：hook 2 つと Haiku の要約、skill 2 つ（`checkpoint`、`resume-work`）、`claude-job`、CLAUDE.md の決まり、この文書。

## 確かめたこと（caspar、2026-12-23）

- 3 台の nixos と home の評価が通る。caspar・melchior の home はビルドできた。
- hook（生成されたラッパー経由、環境変数なし）：記録の作成、セッション名・pid・Remote Control の ID の取得、止まったセッションと同居セッションの表示。0.1 秒以内。
- Haiku の要約：この設計セッションの transcript（約 1.8MB）を材料に、一時ディレクトリで Stop を 3 回起こすと、`systemd-run --user` で起動し、約 20 秒で 47 行の現状ファイルができた。モーダルでの本人の回答（決定）も「本人の決定：」として入った。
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
