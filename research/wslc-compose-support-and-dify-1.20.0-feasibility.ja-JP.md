# wslc-compose のサポート範囲と Dify 1.20.0 の起動可否

調査日：2026-12-06
対象：`bacarndiaye/wslc-compose` 0.7.1（commit `b3978df`）、`wslc` 3.0.5.0（WSL 3.0.5.0）、Dify 1.20.0 の `docker/`
実行環境：Windows 11 Pro 26300。Windows 版 Python から `wslc-compose.exe` を実行。WSL ディストリビューションは使っていない。

## 結論

**Dify 1.20.0 の標準構成は、compose ファイルを書き換えなくても wslc-compose で読み込めて、起動計画も最後まで組み立てられる。ただし、実際に起動してブラウザから使えるかはまだ確認していない。** 現時点では「条件付きで可能性あり」と判断する。採否を分ける論点は次の 2 つ。

1. **マウント上限（実機では再現せず・追記 2026-12-06）：** 標準構成で作られる `-v` 指定は、バインドマウント 26 件と名前付きボリューム 2 件。作者資料は、プレビュー版の wslc に「WSL セッションあたり約 15 マウント」の上限があると報告している。[1][9] しかし、この PC（wslc 3.0.5.0）での別調査では、同時 30 件、同一セッションで累計 50 件のバインドマウントでもエラーは出なかった。上限は少なくとも Dify の規模では障害にならない見込み（[wslc-mount-limit-investigation.ja-JP.md](wslc-mount-limit-investigation.ja-JP.md)）。ただし WSL の最新ソースには上限エラーのメッセージ（`MessageWslcTooManyVirtioFsShares`）が残っており、仕組みそのものが撤去されたかどうかは分からない。
2. **環境変数の優先順位（実機で確認済みの非互換）：** Dify 1.20.0 は、`.defaults` ファイルに書いた `KEY=${KEY-既定値}` を Docker Compose v2.35 以降がルート `.env` の値で展開する前提で作られている。wslc-compose はこの展開にルート `.env` を使わない。そのため、**ルート `.env` やサービス別の `*.env` に書いた設定値が、`.defaults` の既定値で上書きされる。** 既定値のままなら起動に支障はないが、ポート・URL・パスワードなどをカスタマイズしても反映されない。[3][4][5]

それ以外の Compose 機能（`depends_on` の条件、ヘルスチェック、複数ネットワーク、`internal` ネットワーク、`restart: always`、プロファイル、YAML アンカー、`env_file` の `required: false`）は、標準構成で使っている範囲ならすべて wslc のコマンドに変換された。

## 1. wslc-compose の仕組みと前提

- Python 製の CLI で、依存パッケージは PyYAML のみ。compose ファイルを解釈して、`wslc run / create / network create / volume create` などを順番に実行する。デーモンや状態ファイルは持たず、状態はコンテナのラベルで管理する。`--dry-run` を付けると、実行される wslc コマンドをそのまま表示する。[1]
- Microsoft 純正の Compose 対応ではない。Microsoft はロードマップ上、Compose 対応を最優先に挙げているが（[6]、2026-12-03 時点で Open）、提供時期は示していない。Docker Engine 互換 API（`DOCKER_HOST`）の要望も Open のまま。[7][8]
- 動作要件：Windows 11、`wslc` が使えること、Python 3.9 以上（Windows 側でも WSL 側でもよい）。`wslc restart` / `cap_add` を使うには wslc 3.0.5 以上が必要。[1]
- 開発体制：個人の有志プロジェクト（MIT ライセンス）。0.x 系なので破壊的な変更がありうる。作者自身もバージョン固定（`==0.7.1`）を推奨している。[1][2]

## 2. Compose 機能のサポート範囲（0.7.1）

### 対応している主な機能

| 区分 | 内容 |
| --- | --- |
| サービス | `image`、`build`（ローカルのコンテキストのみ。`args` / `target` / `secrets` など）、`command` / `entrypoint`、`environment`、`env_file`（長い構文と `required: false`）、`ports`（長短両方の構文、範囲、UDP）、`user`、`working_dir`、`hostname`、`dns*`、`labels`、`stdin_open` / `tty` |
| 依存関係 | `depends_on` によるトポロジカル順の起動。`service_healthy`、`service_completed_successfully`、`required: false` に対応 |
| ヘルスチェック | `test`（CMD / CMD-SHELL / NONE）、`interval`、`timeout`、`start_period`、`retries`、`disable`。`start_interval` は無視 |
| ストレージ | 名前付きボリューム、バインドマウント（相対パス、Windows パス、`~`、`:ro`）、`tmpfs`。file ソースの `secrets` / `configs` は読み取り専用のバインドマウントとして扱う |
| ネットワーク | 複数ネットワーク、エイリアス、`ipv4_address`、`external`、`driver` / `internal` / IPv4 の IPAM（サブネットは 1 つまで）。`host-gateway` は独自に DNAT を設定して再現 |
| リソース・その他 | `deploy.replicas` / `scale`、CPU とメモリの上限、GPU、`shm_size`、`ulimits`、`restart: always` / `"no"`（wslc 3.0.5 以上）、`cap_add` / `cap_drop`（wslc 3.0.5 以上） |
| ファイル構成 | `-f` による重ね合わせ、`compose.override.yaml` の自動読み込み、`include`、`extends`、`!reset` / `!override`、`profiles` / `COMPOSE_PROFILES`、`pull_policy` |
| 変数展開 | `${VAR:-x}` などを Compose と同じ書式で展開。ネストや `$$` にも対応 |
| コマンド | `up` / `down` / `ps` / `logs` / `exec` / `start` / `stop` / `restart` / `pull` / `build` / `config` / `version` |

### 警告を出して無視するもの

- wslc 側に対応する機能がないもの：`privileged`、`devices`、`sysctls`、`init`、`pid`、`ipc`、`read_only`、`security_opt`、`logging`
- 部分的に未対応のもの：`restart: unless-stopped` / `on-failure`、`bind.propagation`、`volume.nocopy` / `subpath`、`secrets` の `uid` / `gid` / `mode`、`pull_policy: daily` など
- wslc-compose が読み取らないキー：`expose`、`platform`、`volumes_from`、`deploy.placement` など

### エラーで停止するもの

匿名ボリューム、Git や URL の build コンテキスト、`environment:` / `external:` ソースの secrets、IPv6 や複数サブネットの IPAM、`depends_on` / `extends` の循環参照、未宣言のネットワークやボリュームの参照。

### Docker Compose と挙動が違う点（ソースを読んで確認）

| 項目 | Docker Compose | wslc-compose 0.7.1 |
| --- | --- | --- |
| `env_file` 内の `${VAR}` の展開元 | プロジェクトの `.env` とシェル環境（v2.35 以降の Dify は、ルート `.env` の値が優先される前提） | **同じファイル内で上にある行と、プロセスの環境変数だけ**。ルート `.env` や、先に読み込んだ他の env_file は参照しない（`loader.py` の `read_dotenv_lines`）[5] |
| `restart` | コンテナのネイティブな再起動 | stop と start で代用 |
| ポート公開 | 全インターフェース | **Windows のループバック**で公開。WSL ディストリ内から `curl localhost` しても届かない |
| ログの添付 | `up` の後にログを表示 | 同じ（`-d` を付ければ表示しない） |

### wslc（プレビュー〜GA 初期）側の制約

作者の README と MIGRATION.md によるもので、3.0.5.0 で残っているかは未確認。[1][9]

- **マウント上限：** セッションあたり約 15 マウント（`Too many volumes have been mounted (limit: 15)` / `0x8007000e`）。`wslc build` のコンテキストもこの枠に数えられる。解消するには `wsl --shutdown` が必要で、そのとき WSL のコンテナとディストリがすべて止まる。
- **セッションの分離：** セッションは Windows ユーザーごと、かつ管理者権限の有無ごとに分かれる。一般ユーザーと管理者のターミナルからは、互いのコンテナもイメージも見えない。一方で、`127.0.0.1` のポートは両者で取り合いになる。
- **サービスのハング：** セッションがハングすると、管理者権限での `Restart-Service WslService -Force` が必要になる。実行中のコンテナがあるときに `wslc system session terminate` を使うと、wslc 全体がデッドロックしうる。
- **同時実行：** wslc を同時に複数呼び出すと `ERROR_SHARING_VIOLATION` が起きることがある。wslc-compose は wslc を逐次呼び出しているので、この問題には当たらない。

## 3. Dify 1.20.0 標準構成への適用結果

### 3.1 実施した検証（この PC、wslc 3.0.5.0）

| 検証 | 結果 |
| --- | --- |
| `.env.example` → `.env`（`DIFY_AGENT_LOCAL_SANDBOX_AUTH_TOKEN` を生成して設定）の後で `wslc-compose config` | **終了コード 0**。警告はいずれも標準構成外のサービス（`knowledge_fs` の `expose`、`iris` の `init`、`opengauss` の `privileged`）に対するものだけ |
| 実 `wslc.exe` を使った `wslc-compose --dry-run up -d` | **終了コード 0**。ネットワーク 4、ボリューム 2、16 サービスの wslc コマンドが生成された |
| busybox で env_file の優先順位を確認（`.env` に `A=from_dotenv`、続く `x.defaults` に `A=${A-from_defaults}`） | コンテナ内の値は **`A=from_defaults`**。Docker Compose v2.35 以降なら `from_dotenv` になるはずで、Dify の前提と食い違う |
| busybox で Windows パスのバインドマウント（virtiofs）に `chown -R 1001:1001` と `chmod 700` | **成功**。別のコンテナから見ても所有者 `1001` と権限 `drwx------` が保たれていた。`init_permissions` と PostgreSQL のデータディレクトリ要件は満たせる見込み |

### 3.2 標準構成で使っている Compose 機能と対応状況

標準構成のプロファイルは `weaviate,postgresql,collaboration`。

| Dify 側の使い方 | 対応 | 補足 |
| --- | --- | --- |
| YAML アンカー（`x-shared-*` と `<<:`） | ○ | 展開済み |
| `env_file` の長い構文と `required: false`、パス内の `${VECTOR_STORE:-weaviate}` | ○ | 存在しない任意ファイルは読み飛ばす |
| `env_file` 内の `${KEY-既定値}` でルート `.env` を優先させる仕組み | **×** | 3.3 を参照 |
| `depends_on`（`service_completed_successfully` / `service_healthy` / `required: false`） | ○ | 選択されていないプロファイルの依存先（`db_mysql`、`oceanbase` など）は待たない（`dependencies.py`） |
| `healthcheck`（`disable: ${...:-true}` を含む） | ○ | worker と worker_beat は `--no-healthcheck` |
| 複数ネットワークと `internal: true` | ○ | `create` → `network connect` → `start` の順。`ssrf_proxy_network` などは `--internal` で作成 |
| `restart: always` | ○ | wslc 3.0.5 以上で `--restart always` |
| ポート 80 / 443 / 5003 | ○ | Windows のループバックに公開。IIS などがポート 80 を使っていると衝突する |
| 単一ファイルのバインドマウント（nginx や squid のテンプレート） | △ | 生成コマンドは正しい。実際のマウントは未確認 |
| `entrypoint` / `command` 内の `$$` と複数行シェル | ○ | `$` に変換されてコンテナへ渡る |

### 3.3 環境変数の優先順位の非互換（確認済み）

Dify 1.20.0 は、サービスごとに `[任意の *.env] → ./.env → *.defaults` の順で env_file を読み込む。`*.defaults` の中身は `MIGRATION_ENABLED=${MIGRATION_ENABLED-true}` のような形式になっている。Docker Compose v2.35 以降はこの `${...}` をルート `.env` の値で展開するので、`.defaults` が後から読まれてもルート `.env` の値が残る。[3][4]

wslc-compose 0.7.1 は、この `${...}` をプロセスの環境変数と同じファイル内の行だけで展開する。そのため `.defaults` には既定値がそのまま書き出される。wslc の `--env-file` は後に指定したものが優先されるので（busybox で確認済み）、結果として次のようになる。

- **既定値のまま動かす場合は問題ない。** 例えば DB パスワードは、api 側と db_postgres 側が同じ既定値になるので整合する。
- **ルート `.env` やサービス別 `*.env` に書いたカスタマイズは、`.defaults` にあるキーについては効かない。** 例：`SECRET_KEY`、公開 URL（`CONSOLE_API_URL` など）、DB や Redis のパスワード、ログレベル。
- **回避策：** 変える値を、`wslc-compose` を実行する PowerShell の環境変数で渡す（例：`$env:SECRET_KEY = '...'`）。プロセスの環境変数は展開時に最優先になる。もう一つの方法は、配布用に `.defaults` を直接書き換えること。ただし Dify を更新するたびに差分管理が必要になる。
- 追記（2026-12-06）：環境変数で渡す方式には、さらに 2 つの注意点がある。
  - 作り直しの判定は env ファイルそのものの内容で行われるので、環境変数を変えても既存のコンテナーは作り直されない（`--force-recreate` が必要）。
  - `${KEY-既定値}` の既定値に `{...}` を含むキー（`ENDPOINT_URL_TEMPLATE`）は、終わりの `}` を誤って判定し、値の末尾に `}` が 1 つ余分に付く。
  - 手順書には、それぞれの回避策を記載した。
- 補足：`EXPOSE_NGINX_PORT` や `COMPOSE_PROFILES` のように、compose ファイル本体で `${...}` として参照されている値はルート `.env` から展開されるので、正しく反映される。

### 3.4 マウント数と上限

> **追記（2026-12-06）：** この節は上限が残っている場合を想定して書いたもの。その後の実機調査（[wslc-mount-limit-investigation.ja-JP.md](wslc-mount-limit-investigation.ja-JP.md)）では、wslc 3.0.5.0 で同時 30 件・累計 50 件のマウントでも上限エラーは再現しなかった。1 コンテナに 15 件以上をマウントするケースは未検証だが、Dify で最も多い nginx でも 9 件なので影響はない。以下は、将来のバージョンで上限が戻った場合の参考として残す。

dry-run で生成された `-v` 指定は次のとおり。

| サービス | バインドマウント | 名前付きボリューム |
| --- | --- | --- |
| redis | 1 | |
| init_permissions | 2 | |
| db_postgres | 1 | |
| plugin_daemon | 1 | |
| agent_ssrf_proxy | 3 | |
| api / api_websocket / worker | 各 1 | |
| local_sandbox | | 2 |
| nginx | 9 | |
| sandbox | 2 | |
| ssrf_proxy | 3 | |
| weaviate | 1 | |
| **合計** | **26 件（参照元は重複を除いて 22 か所）** | **2 件** |

上限が「`-v` 1 件ごとに 1 マウント」「セッション内で累積」として数える方式なら、起動順（redis → init_permissions → db_postgres → plugin_daemon → agent_backend → agent_ssrf_proxy → api → api_websocket → local_sandbox → web → nginx → …）で 15 件目を超えるのは **nginx の起動時**になる。wslc-compose は失敗したサービスをスキップして残りを続けるが、Dify の画面と API の入口は nginx だけなので、**ブラウザからは使えない**。共有フォルダ単位で数える方式なら影響は小さくなる。どちらの方式で数えるのか、3.0.5.0 で上限が緩和されたのかは、公開情報からは確認できなかった。

上限が残っていた場合の対策案（いずれも未検証）：

- nginx の 9 マウントを減らす。テンプレート群を 1 ディレクトリにまとめる、certbot・SSL 関連を外す、またはテンプレートを焼き込んだ独自イメージを使う。
- ssrf_proxy / agent_ssrf_proxy の 3 ファイルを 1 ディレクトリのマウントにまとめる。
- DB・Redis・Weaviate のデータを、バインドマウントから名前付きボリュームに切り替える。名前付きボリュームが上限の数え方に含まれるかどうかも要確認。
- 毎回 `wsl --shutdown` してから起動する。ハンズオンの手順としては扱いにくい。

### 3.5 その他の注意点

- **イメージサイズと事前取得：** `dify-api` や `dify-web` などのイメージを当日取得すると、社内ネットワークに負荷がかかる。`wslc save` / `wslc load` で配布できるかは別途検証する。MIGRATION.md によると、イメージはセッション単位で保存される。[9]
- **管理者権限：** 参加者が管理者ターミナルと一般ターミナルを混ぜて使うと、「コンテナが消えた」「ポートが使えない」といった事象が起きる。手順書で一般ユーザー権限に統一する。
- **ローカルのポート：** Windows のループバックでしか公開されないので、他の PC からはアクセスできない。ハンズオン用途なら問題ない。
- **KnowledgeFS など標準外のプロファイル：** `expose` や `init`、`privileged` は無視される。標準構成から外れる場合は、改めて確認が必要。

## 4. 判断と次の検証

| 判定 | 内容 |
| --- | --- |
| 設定の読み込み・起動計画 | **可**（Windows 上の実 wslc で確認済み） |
| 既定値での起動 | **未確認だが可能性は高い**。マウント上限は 3.0.5.0 で再現しなかった（追記 2026-12-06） |
| `.env` によるカスタマイズ | **不可**（確認済み）。PowerShell の環境変数で渡すか、`.defaults` を編集すれば回避できる |
| 社内配布の手段として | 実際に起動し、受け入れ基準を確認するまで保留 |

次にやること（会社 PC での受け入れ基準の前に、この PC で実施できる）：

1. 一般ユーザー権限のターミナルで `wsl --shutdown` した後、`wslc-compose up -d` で Dify 1.20.0 の標準構成を実際に起動する。上限エラーが出るか、出るならどのサービスで出るかを記録する。
2. 上限に当たった場合は、3.4 の対策で nginx と ssrf_proxy のマウントを集約した override ファイルを作り、再度試す。
3. `http://localhost/install` で初期設定し、プラグインのインストールとモデル API の呼び出しまで通す。
4. Windows を再起動した後、`restart: always` で自動復帰するか、あるいは `up -d` の再実行でデータが残っているかを確認する。

## Sources

[1] https://github.com/bacarndiaye/wslc-compose （README、0.7.1 / commit b3978df）
[2] https://pypi.org/project/wslc-compose/0.7.1
[3] https://github.com/langgenius/dify/blob/1.20.0/docker/docker-compose.yaml
[4] https://github.com/langgenius/dify/blob/1.20.0/docker/README.md （"Understand which value takes effect"）
[5] https://github.com/bacarndiaye/wslc-compose/blob/v0.7.1/src/wslc_compose/loader.py （`read_dotenv_lines`）
[6] https://github.com/microsoft/WSL/issues/40948
[7] https://github.com/microsoft/WSL/issues/40976
[8] https://blogs.windows.com/windowsdeveloper/2026/09/29/wsl-containers-now-generally-available/
[9] https://github.com/bacarndiaye/wslc-compose/blob/v0.7.1/docs/MIGRATION.md
