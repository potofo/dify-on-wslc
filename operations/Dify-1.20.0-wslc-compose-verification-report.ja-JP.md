![Dify 1.20.0 × wslc compose：PowerShell から wslc compose で Dify を起動する流れ](images/dify-wslc-header.ja-JP.svg)

# Dify-1.20.0-wslc-compose起動手順 ドライラン検証結果

検証日：2026-12-06
対象：[Dify-1.20.0-wslc-compose-setup-guide.ja-JP.md](Dify-1.20.0-wslc-compose-setup-guide.ja-JP.md)（現行版）と、[dify-wslc/](dify-wslc/) 配下のファイル一式（override、便利スクリプト、`settings.psd1`）
検証者：AI エージェント（Claude Code）。手順書のコマンドを、PowerShell でそのまま実行した。

## 結論

**手順書の 1〜7 章と付録 A〜G を最初から順に実行し、コンテナーを起動しない範囲（ドライラン）では、すべて記載どおりに動いた。今回の検証で、手順書の修正が必要な点は見つからなかった。**

- 作業用フォルダは、パスに空白と日本語を含むものを新しく作った（`...\verify4\検証 フォルダ\dify-on-wslc`）。Dify は GitHub から取り直した。
- 手順書の「自律型 AI エージェントによる自動実行」の決まり（PATH の読み込み直し、`-Force` など）に従って実行した。人の判断が必要な操作（実行ポリシーやプロファイルの恒久的な変更、ユーザー環境変数の保存、【管理者モード】の操作、データの削除）は、検証機の設定を変えない方法で代わりに確認した（「1. 検証環境と方法」）。
- 実際の起動・ブラウザでの操作・Cisco SSE 環境での動作は、ドライランでは確認できない。「4. 実起動で確認すべき項目」「5. 社内（Cisco SSE 環境）で確認すべき項目」にまとめた。

## 1. 検証環境と方法

| 項目 | 値 |
| --- | --- |
| OS | Windows 11 Pro 10.0.26300 |
| WSL / wslc | 3.0.5.0 / 3.0.5.0 |
| wslc-compose | 0.7.1 |
| uv | 0.11.11（winget の配布は 0.13.13） |
| git | 2.43.0.windows.1 |
| PowerShell | 7.7.0（主な検証）、Windows PowerShell 5.1.26100（一部のコマンドとスクリプトを確認） |
| 権限 | 【通常モード】（管理者権限の確認コマンドは `False`） |
| Cisco Secure Client | なし |

検証機の設定を変えないため、次の手順は代わりの方法で確認した。

| 手順書の操作 | 検証での代わりの方法 |
| --- | --- |
| 1-2 ユーザー環境変数への保存（`SetEnvironmentVariable(..., 'User')`） | 今のシェルの環境変数（1 行目）だけで進めた。ユーザー単位での保存・読み出し・削除は、以前の検証で別名の変数を使って確認済み |
| 2-1 uv による導入 | 隔離したディレクトリに導入した。インストール済みの Python を使わない設定（`UV_PYTHON_PREFERENCE=only-managed`）にして、「Python のない PC」を再現した |
| 2-2 `Set-ExecutionPolicy -Scope CurrentUser` | `-Scope Process -Force` で確認した |
| 2-3 プロファイルへの追記 | 同じ内容の一時ファイルを、`-NoProfile` のシェルで読み込んだ |
| コンテナー・ネットワーク・ボリュームの作成 | `--dry-run` で、実行される wslc のコマンドを確認した。wslc に対して実際に行ったのは、`version`、`ps`、`list`、`network list`、`volume list`、`images`、`network inspect` などの読み取りだけ |

## 2. 章ごとの結果

### 前提条件・1 章

| 対象 | 結果 | 確認内容 |
| --- | --- | --- |
| 【通常モード】の確認コマンド | ✅ | `False`（PowerShell 7 と 5.1） |
| 1-1 `wsl --version` / `git --version` / ポートの確認 | ✅ | WSL 3.0.5.0、git 2.43.0。ポート 80 / 443 / 5003 / 9200 を使っているものは 0 件 |
| 1-2 `$env:DIFY_WSLC_HOME = (Get-Location).Path` | ✅ | 空白と日本語を含むパスが入った。`Test-Path ...docker-compose.override.yaml` → `True` |

### 2 章（ツールの導入）

| 対象 | 結果 | 確認内容 |
| --- | --- | --- |
| winget に uv がある | ✅ | `winget show --id astral-sh.uv` → 「見つかりました uv [astral-sh.uv]」、バージョン 0.13.13 |
| 2-1 `uv tool install "wslc-compose==0.7.1"` | ✅ | Python のない状態から導入できた（`Installed 2 executables: wslc, wslc-compose`）。`wslc-compose version` → `wslc 3.0.5.0` / `wslc-compose 0.7.1`（手順書の表示どおり） |
| 2-1 `uv tool update-shell` | ✅ | 導入済みの環境では `already in PATH` と表示され、何も変わらない |
| 2-2 `Get-ExecutionPolicy -List` | ✅ | 各スコープを表示できた（MachinePolicy / UserPolicy / CurrentUser は `Undefined`、LocalMachine は `RemoteSigned`） |
| 2-2 `Set-ExecutionPolicy ... -Force` | ✅ | 確認を求められずに `RemoteSigned` になった（`-Scope Process` で確認） |
| 2-3 PATH を設定する前の `wslc compose` | ✅（手順書どおりのエラー） | 「認識されないコマンド: 'compose'」 |
| 2-3 プロファイルの 1 行 | ✅ | PowerShell 7 でも 5.1 でも、`wslc` が `%USERPROFILE%\.local\bin\wslc.exe` を指し、`wslc compose version` が動いた |
| AI エージェント向けの PATH の読み込み直し | ✅ | 同じシェルのまま `wslc` がラッパーを指し、`wslc compose version` が動いた |

### 3 章・4 章（Dify の取得、設定ファイルの配置）

| 対象 | 結果 | 確認内容 |
| --- | --- | --- |
| 3 `git clone -c core.autocrlf=false --depth 1 --branch 1.20.0 ...` | ✅ | 約 25 秒、約 187 MB。`git describe --tags` → `1.20.0` |
| 4-1 override のコピー | ✅ | `..\..\operations\dify-wslc\` からの相対パスでコピーできた |
| 4-2 `.env` の作成 | ✅ | 4 行が表示された：`COMPOSE_PROFILES=elasticsearch-ja,postgresql,collaboration`、64 桁のトークン、`VECTOR_STORE=elasticsearch-ja`、`COMPOSE_PROJECT_NAME=dify`。BOM なし、CR なし |
| Dify のファイルを変えていないか | ✅ | `git status --porcelain --ignored` に出たのは `docker/.env` と `docker/docker-compose.override.yaml` だけで、どちらも Dify の `.gitignore` の対象 |
| 4-3 `wslc compose config` | ✅ | 終了コード 0。警告は `knowledge_fs` / `iris` / `opengauss` の 3 件だけ（手順書の記載どおり） |
| 4-3 マウント数 | ✅ | `Count` = 5 |
| 4-3 ベクトルストアの受け渡し | ✅ | `--name dify-api-1` の行に `-e VECTOR_STORE=elasticsearch-ja` |

### 5〜7 章（起動・動作確認・日常の操作）

| 対象 | 結果 | 確認内容 |
| --- | --- | --- |
| 5 `wslc compose up -d --wait-timeout 600`（`--dry-run`） | ✅ | 終了コード 0。コンテナー 16、ネットワーク 4、名前付きボリューム 8 の作成計画。`weaviate` は作られない |
| 5 起動順 | ✅ | `redis` → `init_permissions` → `db_postgres` → `ssrf_proxy` → `plugin_daemon` → `agent_backend` → `agent_ssrf_proxy` → `api` → … の順。ssrf_proxy が plugin_daemon より先 |
| 5 Elasticsearch | ✅ | `-e VECTOR_STORE=elasticsearch-ja -e node.store.allow_mmap=false -p 9200:9200 -v dify_dify_es01_data:/usr/share/elasticsearch/data -m 2g` |
| 5 ネットワーク | ✅ | `dify_default` → `--subnet 10.250.0.0/24 --gateway 10.250.0.1`。`dify_ssrf_proxy_network` / `dify_local_sandbox_proxy_network` / `dify_agent_sandbox_network` → それぞれ `10.250.1〜3.0/24`、いずれも `--internal` |
| 5 plugin_daemon | ✅ | `-e HTTP_PROXY=http://ssrf_proxy:3128 -e HTTPS_PROXY=http://ssrf_proxy:3128 -e NO_PROXY=localhost,127.0.0.1,api`。元の `PLUGIN_REMOTE_INSTALLING_PORT=5003` も残っている |
| 5 ssrf_proxy | ✅ | 既定値では、許可リストと社内プロキシの値が空で渡る（Dify 標準の動作）。起動処理に、社内プロキシの行を追加する処理が含まれている |
| 5 `wslc compose pull`（`--dry-run`） | ✅ | 終了コード 0。`wslc.exe pull redis:6-alpine` から順に生成された |
| 6 `wslc compose ps` | ✅ | 終了コード 0（コンテナーがないので、ヘッダーだけが表示される） |
| 6 `wslc network inspect dify_default` | 未検証 | ドライランではネットワークを作らないので、「ネットワークが見つかりません」になる。実起動で確認する |
| 6-2 kuromoji の確認コマンド | ✅（渡り方） | `wslc.exe exec -i elasticsearch bin/elasticsearch-plugin list` が生成された |
| 6-2 `_analyze` の PowerShell | ✅（構文） | PowerShell 5.1 でもエラーなく実行できた（認証ヘッダーと UTF-8 の本文の作成まで） |
| 6-2 `vdb-migrate` | ✅（渡り方） | `wslc.exe exec -i -t dify-api-1 flask vdb-migrate` |
| 7 `exec api bash`（`--dry-run`） | ✅ | `wslc.exe exec -i -t dify-api-1 bash` |
| 7 `logs -f api` / `stop` / `start` / `restart api`（`--dry-run`） | ✅（渡り方） | コンテナーがないため、`no containers found`（終了コード 1）になる |
| 7 `down` / `down -v`（`--dry-run`） | ✅（渡り方） | 終了コード 0。削除対象がないので、出力はない |
| 7 本物の wslc のコマンド | ✅ | `wslc list -a` / `network list` / `volume list` / `images` は、いずれも終了コード 0 |

### 付録

| 対象 | 結果 | 確認内容 |
| --- | --- | --- |
| A-1 キーが `.defaults` にあるかの確認 | ✅ | `CONSOLE_API_URL=${CONSOLE_API_URL:-}` が表示された。`SECRET_KEY` は 0 件で、手順書の記載と一致 |
| A-2 ポートの変更（環境変数 4 つ + `--force-recreate`） | ✅ | nginx は `-p 8080:80`。wslc-compose の展開処理に通すと、`NEXT_PUBLIC_SOCKET_URL=ws://localhost:8080`、`TRIGGER_URL=http://localhost:8080`、`ENDPOINT_URL_TEMPLATE=http://localhost:8080/e/{hook_id}`（末尾の `}` が正しく 1 つ）になった |
| B バックアップ | ✅（渡り方） | `wslc.exe exec -i dify-db_postgres-1 pg_dump -U postgres -Fc -f /tmp/dify.dump dify`。`wslc cp` は `CONTAINER:PATH` 書式に対応（ヘルプで確認） |
| C バージョンアップ | ✅ | 1.20.0 が最新のため、代わりに 1.19.0 で確認した。タグの取得と切り替えの後も `.env` と override は残り、1.19.0 でも `config` は終了コード 0、マウントは 5 件、`VECTOR_STORE` も api に渡った。その後 1.20.0 に戻した |
| E `dify\docker` 以外で実行した場合 | ✅ | `wslc-compose: no compose file found (looked for compose.yaml / ... in this directory and parents)`、終了コード 1（手順書の記載どおり） |
| F `setup.cmd`（初回） | ✅ | 全項目が `[OK]`：wslc、git、wslc-compose、Dify（1.20.0）、override のコピー、`.env` の作成、`settings.psd1`、ポート 80 / 443 / 5003、`config`、マウント 5 件、ベクトルストア |
| F `setup.cmd`（2 回目） | ✅ | 「配置済み（最新）」「作成済み（変更しない）」 |
| F `dify.cmd` | ✅ | `help` が使い方を表示。`--dry-run up` は 16 コンテナーの計画。`--dry-run open` は URL を表示するだけで、ブラウザは開かない。`down -v` は、確認で `DELETE` 以外を入力すると「中止した」（終了コード 1） |
| F `settings.psd1` | ✅ | `HttpPort = 8080` と `Env.CONSOLE_API_URL` を設定し、前回の指紋と異なる状態で `--dry-run up` を実行した。変更を検知し、nginx は `-p 8080:80` になった |
| F-3 設定を環境変数に適用する 1 行 | ✅ | `EXPOSE_NGINX_PORT=8080`、`CONSOLE_API_URL=http://dify.example.local`、`ENDPOINT_URL_TEMPLATE=http://localhost:8080/e/{hook_id`（wslc-compose の不具合への対処済みの値）が設定された |
| F RemoteSigned での `.ps1` の直接実行 | ✅ | `pwsh -ExecutionPolicy RemoteSigned` から `dify.ps1 --dry-run up` を実行し、16 コンテナーの計画 |
| G-1 経路の確認コマンド | ✅ | 実行できた（検証機は VPN がないため、表示されたのは WSL と Hyper-V の経路 6 件） |
| G-4 許可リスト | ✅ | `.env` の `SSRF_PROXY_ALLOW_PRIVATE_IPS=172.20.10.0/24,10.1.2.3` が、ssrf_proxy に渡った |
| G-5 plugin_daemon を元に戻す | ✅ | `.env` に `PLUGIN_DAEMON_HTTP_PROXY=` / `PLUGIN_DAEMON_HTTPS_PROXY=` を書くと、空の値が渡った（Dify 標準の直接通信） |
| G-6 多段プロキシ | ✅（渡り方） | `.env` の `SSRF_UPSTREAM_PROXY_HOST=proxy.example.co.jp` / `_PORT=8080` が、ssrf_proxy と agent_ssrf_proxy の両方に渡った |

## 3. ドライラン以外で確認済みの事項（これまでの検証）

設計の根拠として、これまでに一時的なコンテナーやネットワークを使って実機で確認した事項。いずれも確認後に削除済み。

| 事項 | 結果 | 関係する箇所 |
| --- | --- | --- |
| マウント上限（約 15 件） | wslc 3.0.5.0 では再現しなかった（同時 30 件、累計 50 件）。[wslc-mount-limit-investigation.ja-JP.md](../research/wslc-mount-limit-investigation.ja-JP.md) | 付録 D、override |
| Windows のフォルダでの `chown` / `chmod` | virtiofs 上で成功し、別のコンテナーから見ても保持された | 付録 D |
| 空白・日本語を含むパスのマウント | ファイル名と UTF-8 の内容を読めた | 1-2 |
| `-e` と `--env-file` の優先順位 | `-e` が優先される（`--env-file` に `weaviate`、`-e` に `elasticsearch-ja` を渡すと `elasticsearch-ja`） | 付録 A-1、付録 D（`VECTOR_STORE`） |
| `.env` が `.defaults` に負ける | wslc-compose 0.7.1 では、`.env` の `A=from_dotenv` が `.defaults` の `A=${A-from_defaults}` に上書きされた | 付録 A-1 |
| VM の `vm.max_map_count` | 65530（Elasticsearch の推奨は 262144） | 付録 D（`node.store.allow_mmap=false`） |
| 名前付きボリュームの所有者の引き継ぎ | 新しいボリュームに、イメージ側の所有者が引き継がれた | 付録 D（Elasticsearch のデータ） |
| `-m 2g`（小文字の単位） | 受け付けられた | Elasticsearch のメモリ上限 |
| IPAM（`subnet` / `gateway` / `internal`） | wslc-compose が受け付け、コンテナーが `10.250.x.x` を得た。既存のネットワークにサブネットを後から指定すると `conflicts with the requested settings: ipam.subnet` で止まり、`down` → `up` で反映された | 付録 G-2・G-3 |
| plugin_daemon がプロキシの設定をどう扱うか | dify-plugin-daemon 0.6.15 のソースで、`SSRF_PROXY_*` を参照せず、`HTTP(S)_PROXY` / `NO_PROXY` だけを使うことを確認 | 付録 G-5 |
| 多段プロキシ | 社内プロキシ役の Squid を立てて確認した。HTTP / HTTPS とも `FIRSTUP_PARENT` で中継された。イントラにしかない宛先には社内プロキシ役が接続した。プライベートアドレスに解決される宛先は 403 になり、許可リストに追加すると 200 になった。Dify 内部宛ては `HIER_DIRECT` だった。ssrf_proxy の起動直後に社内プロキシに接続できないと、数秒間は `TCP_TUNNEL/500` になった | 付録 G-6 |
| AI エージェントのシェルからの wslc の実行 | `wslc run` / `list` / `exec` / `network` / `volume`、`wslc compose up -d` / `logs` / `down` が動いた | 「自律型 AI エージェントによる自動実行」 |

## 4. 実起動で確認すべき項目

ドライランでは確認できない。初回の実起動で記録する（手順書 6 章のチェック項目を含む）。

- [ ] `wslc compose up -d` が終了コード 0 で終わる（失敗したサービスがない）
- [ ] override の起動処理（nginx と 2 つの Squid で、設定ファイルをコピーしてから元の起動スクリプトを実行する）が動き、各コンテナーが実行中を保つ
- [ ] 名前付きボリューム上で `init_permissions` が終了コード 0 で終わり、`db_postgres` が healthy になる
- [ ] `elasticsearch` が、プラグインのインストール後に実行中になる（`node.store.allow_mmap=false` で起動する）。`bin/elasticsearch-plugin list` に `analysis-icu` と `analysis-kuromoji` が出る。`_analyze` で日本語が単語に分割される
- [ ] `wslc network inspect dify_default` の `"Subnet"` が `10.250.0.0/24`
- [ ] `api` が healthy になり、`/install` で管理者を作成できる
- [ ] プラグインのインストール、モデル API の呼び出し、コードノード（`sandbox`）の実行が通る。`wslc compose logs ssrf_proxy` に、`marketplace.dify.ai` / `pypi.org` / モデルの API への通信が記録される
- [ ] 「高品質」のナレッジを作ると、インデックスの設定に `kuromoji_tokenizer` が含まれる。ハイブリッド検索の検索テストで、日本語のクエリに結果が返る
- [ ] Dify の画面の操作が、手順書の表記（「チャンク設定」「インデックス方法」「ハイブリッド検索」など）と一致する
- [ ] `stop` / `start` / `restart` / `down` / `up` の後もデータが残る。`down -v` で名前付きボリュームが削除される
- [ ] Windows を再起動した後、`restart: always` で自動で復帰する
- [ ] ポートを変えたとき（付録 A-2 / F-3）、共同編集（WebSocket）が新しいポートで動く
- [ ] バックアップ手順（`pg_dump -Fc` と `wslc cp`）でダンプを取り出せる
- [ ] 実際の `$PROFILE` に 2-3 の 1 行を書いた状態で、新しい PowerShell から `wslc compose` が動く。1-2 で保存したユーザー環境変数が、新しい PowerShell で読める
- [ ] 【管理者モード】で、確認コマンドが `True` を返す

## 5. 社内（Cisco SSE 環境）で確認すべき項目

個人の検証機には Cisco Secure Client がないため、未検証。社内に持ち込んで確認し、手順書（主に付録 G）を修正する。

- [ ] VPN に接続した状態で、付録 G-1 の経路を確認し、`10.250.0.0/16` と重なっていないこと
- [ ] VPN に接続した状態で、Windows から Dify の画面が開け、コンテナーから社内のホストに届く
- [ ] 社内プロキシのホスト名・ポート・認証方式（Basic / NTLM / Kerberos / 認証なし）。NTLM / Kerberos の場合、付録 G-6 の方法は使えない
- [ ] `wslc compose logs ssrf_proxy` に `[override] upstream proxy: ...` が出て、`Connection to corp_upstream failed` が続かない
- [ ] コンテナーの中から、Azure OpenAI / Microsoft Foundry のエンドポイント名を名前解決したときの結果（プライベートアドレスか、解決できないか）と、許可リストが必要かどうか
- [ ] Azure OpenAI（イントラのエンドポイント）をモデルプロバイダーとして登録でき、ssrf_proxy のログで `FIRSTUP_PARENT`（社内プロキシ経由）になっている
- [ ] TLS の検査の有無と、ルート CA 証明書が必要かどうか（`SSL certificate verify failed` などが出ないか）
- [ ] イメージの取得と、Elasticsearch のプラグインの取得に、社内プロキシの設定が別途必要かどうか（`CLI_JAVA_OPTS` など）
- [ ] `SSRF_PROXY_ALLOW_PRIVATE_IPS` に社内の API を書くと、HTTP リクエストノードから呼べる

## 6. これまでの改訂で修正した主な点（参考）

これまでの版の検証で見つけて直した点。現行の手順書には反映済み。

- `wslc-compose version` の出力順の誤り
- `.env` で効かないキーの例の誤り（`SECRET_KEY` は `.defaults` になく、`.env` で設定できる）
- ポート変更時に、ポート 80 前提の URL 3 つを合わせていなかった。wslc-compose が URL の末尾に `}` を余分に付ける不具合への対処を追加
- 環境変数を変えてもコンテナーが作り直されない点の追記
- PowerShell 5.1 で、バックアップ手順の引数の `"` が失われる点の修正
- `wslc compose` は、PATH を設定しないと本物の wslc に渡って失敗する点の対処（2-3）
- PowerShell 7 から `.cmd` を呼ぶと、5.1 が PowerShell 7 のモジュールパスを引き継いで失敗していた点の修正
- compose ファイルが見つからないときのエラーメッセージの記載の誤り
- 確認コマンド `Select-String 'dify-api-1 '` が `Creating dify-api-1 ...` の行に当たる点の修正
- `.env` の `VECTOR_STORE` / `SSRF_PROXY_ALLOW_PRIVATE_*` が api や ssrf_proxy に届かない点の対処（override の `environment`）
- plugin_daemon が ssrf_proxy を経由しない点の対処（付録 G-5）
- 多段プロキシで、Dify 内部宛ての通信まで社内プロキシに送られていた点の修正（`always_direct`）
- `dify.cmd --dry-run open` でブラウザが開いていた点の修正

## 7. 検証で作成したもの

すべて scratchpad 内にあり、プロジェクトのフォルダ・既存の wslc-compose のインストール・実行ポリシー・PowerShell のプロファイル・ユーザー環境変数には影響していない。検証の終了時に、次のことを確認した。

- wslc に `dify` の名前を含むコンテナー・ネットワーク・ボリュームは 0 件
- ユーザー環境変数 `DIFY_WSLC_HOME` は未設定
- CurrentUser の実行ポリシーは `Undefined`
- PowerShell のプロファイルはなし

作成したものは次のとおり。

- Dify 1.20.0 の clone（約 187 MB）と、検証用の `operations\` のコピー、`.env`、override
- 隔離した場所に導入した uv の tool 環境（Python を含む）
- 一時プロファイルと、検証用スクリプト（`verify-all.ps1`）、その実行ログ

## 8. 所要時間（参考）

ドライラン検証で測った、コマンドの実行時間。人が実施する場合の作業時間は、手順書の「所要時間の目安」を参照する。

| 手順 | 実測 | 備考 |
| --- | --- | --- |
| 2-1 `uv tool install "wslc-compose==0.7.1"` | 約 6 秒 | Python のない状態から、uv が Python（約 61 MB）を取得する時間を含む |
| 3 章 `git clone` | 約 22〜25 秒 | 約 187 MB。3 回の検証の範囲 |
| 4-3 `wslc compose config` / `--dry-run up -d` | 数秒 | |
| 付録 F `setup.cmd` | 数秒〜十数秒 | 前提の確認、override のコピー、`.env` の作成、設定の確認まで |

ドライランではイメージの取得とコンテナーの起動を行わないため、最も時間のかかる 5 章（初回の起動。約 24 分）と、画面での操作（約 20 分）は含まれない。これらは [実行結果](Dify-1.20.0-wslc-compose-execution-report.ja-JP.md) の「9. 所要時間（実測）」で測った。

手順書の目安（初回の導入で合計約 1 時間 30 分。うち人の作業が約 60 分、待ち時間が約 30 分）は、これらの実測に、人がコマンドを読んで入力する時間と、PowerShell を開き直す時間を加えて見積もったものである。
