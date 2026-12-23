## セッションの引き継ぎ
- セッションは使い捨て。ホストやサービスの再起動で前触れなく落ちる前提で動く。文脈はセッションの外に置く。
- 現状ファイル（`~/.local/state/claude-handoff/status/<owner__repo>/<topic>.md`）は、節目（commit・merge、10 ターンごと、圧縮の前、終了）で hook が Haiku に書き直させる。git が動かない区切り（設計を決めた・本人の判断待ちになった・長い処理を始めた）ですぐ残したいときは `/checkpoint` を使う。
- 「続き」「再開」と頼まれたら `/resume-work`。起動時の `[引き継ぎ]` は目次なので、頼まれるまで中身を読みに行かない。
- 10 分を超えそうな処理は `claude-job start <name> -- <command>` でセッションの外で動かす（`&`・`nohup` はサービスの再起動で一緒に止まる）。定期の確認はセッションに持たせない（`/loop`・CronCreate・Monitor はセッションと一緒に消える）。定期にしたいものは本人に dotnix の timer か HIBIKI・SAYORI への載せ方を提案する。
- `~/Documents/Programs` のような共有フォルダでリポジトリを書き換えるときは、`git worktree add ../<repo>.worktrees/<topic> -b <branch>` で自分の作業ツリーを作る。起動時の `[引き継ぎ]` に同じリポジトリの生きているセッションが出ていたら、そのセッションの作業ツリーには書かない。
