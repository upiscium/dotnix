# Global Agent Rules

Repository-local `AGENTS.md` and Agent Core rules take precedence over this file.

## VM・LXC の IP を決めるとき（台帳は RackPeek）
- 台帳は RackPeek（MCP `rackpeek`）。台帳に無いことは、IP が空いている証明にならない（DHCP の機器は載っていない）。
- 手順:
  1. 台帳を見る: `list_resources`（kind `System`）で使用中の IP を並べて候補を選び、`search_resources` にその IP を渡して、`matchedValue` が完全に同じ項目が無いことを確かめる（部分一致で返るため）。`get_subnets` は Service の IP しか数えないので使わない。
  2. 重複を確かめる: 停止中も含む Proxmox の全ゲストの設定（`pvesh get /cluster/resources --type vm` と各ゲストの `pct config` / `qm config` の net・ipconfig）、`ping` と `ip neigh`（ARP）。
  3. 台帳に予約を書く: `upsert_resources` で System を足し、ラベル `status: reserved`・`reserved-by`（セッション名）・`reserved-at`（時刻）を付ける。書いたあと `search_resources` で読み直し、同じ IP の別の項目があれば、あとから書いた側が予約を消して 1 に戻る。
  4. 作る。
  5. 台帳を更新する: `vmid`・`status`・`runsOn` を実物に合わせ、予約のラベルを外す。
  6. 失敗したら予約を消す（`delete_resource`）。
- 制約: RackPeek には排他もバージョン確認も無い。複数の Agent が同時に同じ IP を取るのは防げない。ゲストを作る Agent は同時に 1 つだけにする。
- LAN（192.168.100.0/24）は DHCP の範囲を確かめていない。LAN に置くときは本人に聞く。
