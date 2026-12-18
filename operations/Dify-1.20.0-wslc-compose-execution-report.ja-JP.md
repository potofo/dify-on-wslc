![Dify 1.20.0 × wslc compose：PowerShell から wslc compose で Dify を起動する流れ](images/dify-wslc-header.ja-JP.svg)

# Dify-1.20.0-wslc-compose起動手順 実行結果

実行日：2026-12-06
対象：[Dify-wslc-compose-setup-guide.ja-JP.md](Dify-wslc-compose-setup-guide.ja-JP.md)（実行時は 1.20.0 版）
実行者：AI エージェント（Claude Code）。手順書の「自律型 AI エージェントによる自動実行」の決まりに従い、【通常モード】の PowerShell でコマンドを実行した。
実行場所：プロジェクトフォルダ `D:\Developments\dify-on-wslc`（`$env:DIFY_WSLC_HOME`）

## 結論

**手順書どおりに実行して、Dify 1.20.0 を wslc で起動できた。** 15 個のコンテナーがすべて実行中になり、次のことを確認した。

- API と画面が応答する（`/install` が 200）
- Elasticsearch で日本語の形態素解析（kuromoji）が動く
- api と worker が使うベクトルストアが `elasticsearch-ja` になっている
- ネットワークのサブネットが `10.250.0.0/24` に固定されている
- plugin_daemon の通信が ssrf_proxy を経由している
- バックアップを取り出せる
- `stop` / `start` と `down` / `up -d` の後もデータが残る

実行中に、手順書と override の不足・不具合が 5 件見つかった。いずれも修正し、修正後の動作も確認した（「3. 見つかった問題と対処」）。

Dify の画面での初期設定は、手順書で「人が操作する」と定めているため、AI エージェントは実施していない。

**その後、利用者が画面で初期設定と動作確認を行い、Dify が動作することを確認した（追記）。** 管理者アカウントの作成、OpenRouter プラグインのインストールとモデルの登録、ナレッジの作成（埋め込みと Elasticsearch への登録）、チャットボットの作成と実行（ナレッジ検索 → LLM → 回答）まで完了した。詳細は「8. 利用者による画面での動作確認」。

## 1. 実行環境

| 項目 | 値 |
| --- | --- |
| OS | Windows 11 Pro 10.0.26300 |
| WSL / wslc | 3.0.5.0 |
| wslc-compose | 0.7.1（以前に pipx で導入済みのもの。「3.」の #1） |
| uv / git | 0.11.11 / 2.43.0 |
| PowerShell | 7.7.0（AI エージェントのシェル） |
| ディスクの空き | C: 94 GB、D: 280 GB（実行前） |
| VM のメモリ / CPU | 25 GiB / 16 コア |
| ネットワーク | 社内プロキシなし、Cisco Secure Client なし |

## 2. 章ごとの実行結果

| 章 | 結果 | 内容 |
| --- | --- | --- |
| 1-1 前提の確認 | ✅ | 【通常モード】（確認コマンドは `False`）。WSL 3.0.5.0、git 2.43.0。ポート 80 / 443 / 5003 / 9200 は空いていた |
| 1-2 プロジェクトフォルダの登録 | ✅ | `DIFY_WSLC_HOME=D:\Developments\dify-on-wslc` を、今のシェルとユーザー環境変数の両方に登録。`Test-Path` → `True` |
| 2-1 uv と wslc-compose | ⚠️→対処 | uv は導入済み（0.11.11）だったので、`winget install` は行わなかった。`uv tool install "wslc-compose==0.7.1"` は `error: Executables already exist: wslc-compose.exe, wslc.exe` で止まった（以前に pipx で 0.7.1 を導入していたため）。同じバージョンなので、上書きせずに pipx 版を使った。`wslc-compose version` → `wslc 3.0.5.0` / `wslc-compose 0.7.1`。手順書に、この場合の扱いを追記した |
| 2-2 実行ポリシー | ✅ | CurrentUser を `RemoteSigned` に設定（PowerShell 7・5.1 とも）。AI エージェントのシェルはプロセス単位で `Bypass` のため、「より具体的なスコープでオーバーライドされる」との表示が出たが、設定は反映された |
| 2-3 `wslc compose` を使えるようにする | ✅ | PowerShell 7 のプロファイル（`ドキュメント\PowerShell\Microsoft.PowerShell_profile.ps1`）に 1 行を追加。新しく起動した PowerShell で、`wslc` がラッパーを指し、`wslc compose version` が動いた |
| 3 Dify の取得 | ✅ | `git clone ... --branch 1.20.0` が約 23 秒。`git describe --tags` → `1.20.0` |
| 4-1・4-2 設定ファイルの配置 | ✅ | override をコピーし、`.env` を作成（`COMPOSE_PROFILES=elasticsearch-ja,postgresql,collaboration`、64 桁のトークン、`VECTOR_STORE=elasticsearch-ja`、`COMPOSE_PROJECT_NAME=dify`）。Dify の追跡対象のファイルは変更なし（`git status` に出たのは `.gitignore` の対象の 2 件だけ） |
| 4-3 設定の確認 | ✅ | `config` は終了コード 0（警告は既知の 3 件だけ）。マウントは 5 件。api に `-e VECTOR_STORE=elasticsearch-ja` が渡る |
| 5 起動 | ✅ | `wslc compose up -d --wait-timeout 600` が終了コード 0、約 24 分（大半はイメージの取得。合計約 9 GB）。16 個のコンテナーを依存関係の順に作成した。エラーや、起動を見送ったサービスはない |
| 6 動作確認（コンテナー） | ✅ | 15 個のコンテナーが実行中。`api` / `db_postgres` / `redis` / `elasticsearch` / `sandbox` / `local_sandbox` は healthy。`init_permissions` は終了コード 0。`wslc network inspect dify_default` → `"Subnet": "10.250.0.0/24"` |
| 6 動作確認（画面・API） | ⚠️→対処 | `/console/api/setup` → 200（`{"step":"not_started","setup_at":null}`）。`http://localhost/` と `/install` は、起動直後は 20 秒でタイムアウトした（web の準備中）。少し後には `/install` が 200（約 2.5 秒）、`/` が `/install` へのリダイレクト（307）。手順書に注意書きを追記した |
| 6 ベクトルストア | ✅ | api と worker のコンテナーの中で `VECTOR_STORE=elasticsearch-ja` |
| 6-2 kuromoji | ✅ | `bin/elasticsearch-plugin list` → `analysis-icu`、`analysis-kuromoji`（起動時に artifacts.elastic.co から取得した）。`_analyze` で「東京都で開催されたイベントに参加しました」→「東京 / 都 / 開催 / イベント / 参加」（手順書の例と一致） |
| 7 日常の操作 | ✅ | `logs -n`、`exec -T api python ...`（Python 3.13.18）、`wslc volume list`（名前付きボリューム 8 個）が動いた |
| 7 `stop` → `start` | ✅（`stop` の終了コードは 1） | `start` 後に 16 個のコンテナーが動き、API は 200 を返した。DB のマイグレーションの版（`f8b6e2c4a901`）は変わらず、データは残った。`stop` が終了コード 1 になった原因は特定できていない（停止済みのコンテナーへの `stop` は 0 を返すことを確認したので、その理由ではない） |
| 7 `down` → `up -d` | ✅ | `down` は終了コード 0（約 4 分 20 秒）で、名前付きボリューム 8 個は残った。`up -d` は終了コード 0（約 3 分 40 秒）。マイグレーションの版は変わらず、kuromoji も入り直した。ただし `up -d` の直後は、api の起動中のため API が `502 Bad Gateway` になり、約 1 分後に 200 になった（手順書に追記） |
| 付録 B バックアップ | ✅ | `pg_dump -Fc` → `wslc cp` で、547 KB のダンプを取り出せた（先頭が `PGDMP` で、正しい形式） |
| 付録 G-5 plugin_daemon | ✅ | コンテナーの中で `HTTP_PROXY=http://ssrf_proxy:3128` などを確認。ssrf_proxy のログに、plugin_daemon（10.250.0.5）から `pypi.org` などへの `CONNECT` が記録され、ssrf_proxy を経由していることが分かった |

## 3. 見つかった問題と対処

| # | 問題 | 対処 | 対処後の確認 |
| --- | --- | --- | --- |
| 1 | **2-1：** 以前に pipx などで wslc-compose を入れていると、`uv tool install` が `Executables already exist` で止まる。手順書にこの場合の記載がなかった | 手順書の 2-1 と付録 E に、0.7.1 ならそのまま使ってよいことと、別のバージョンならアンインストールまたは `--force` で上書きすることを追記した | — |
| 2 | **6 章：** 起動直後は、画面がタイムアウトしたり、API が 502 を返したりする。手順書に記載がなかった | 6 章に注意書きを、付録 E に 1 行を追加した（`dify-api-1` が `(healthy)` になるまで待つ） | — |
| 3 | **plugin_daemon が中国の PyPI ミラーに接続する。** dify-plugin-daemon 0.6.15 は既定（`PIP_MIRROR_AUTO_DETECT=true`）で、起動のたびに `mirrors.aliyun.com` と `pypi.tuna.tsinghua.edu.cn` に試しに接続し、公式の pypi.org より 10% 以上速ければ、プラグインの依存パッケージをそのミラーから取得する（ソースの `cmd/server/main.go` で確認）。Dify の設定ファイルにはこの項目がない。ssrf_proxy のログに、両ミラーへの接続が記録された（今回はミラーは選ばれていない） | ユーザーの指示により、override の plugin_daemon に `PIP_MIRROR_AUTO_DETECT: ${PIP_MIRROR_AUTO_DETECT:-false}` を追加した。社内ミラー用の `PIP_MIRROR_URL` も、`.env` から渡るようにした（`.defaults` に負けて効かないため）。手順書の付録 G-5 に記載した | plugin_daemon だけが作り直され、コンテナーの中で `PIP_MIRROR_AUTO_DETECT=false`。作り直した後は、ミラーへの接続も pypi.org への試験接続もなくなった |
| 4 | **plugin_daemon のクラスター内の生存確認が ssrf_proxy に送られて拒否される。** plugin_daemon を作り直した直後、古いノードに対するヘルスチェック（`http://10.250.0.5:5002/health/check` など）が `HTTP_PROXY` に従って ssrf_proxy に送られ、`TCP_DENIED/403` になった。付録 G-5 の対策（`HTTP_PROXY` の設定）による副作用 | override の plugin_daemon の `NO_PROXY` に、`plugin_daemon,10.250.0.0/24,10.250.1.0/24`（plugin_daemon が属するネットワーク）を追加した。手順書の付録 G-5 にも記載した | 作り直した後、90 秒の間に ssrf_proxy への通信は 0 件（拒否もなし）。クラスターのノードは 1 つで、ヘルスチェックは `"status":"ok"` |
| 5 | **dry-run の表示：** すでにコンテナーが動いているときも、`wslc compose --dry-run up -d` は全コンテナーの「Creating」を表示する。実際の `up -d` では、変更のあるもの（今回は plugin_daemon）だけが作り直された | 手順書の「自動実行できるようにしている点」に、この挙動を追記した | — |

修正した override は、原本（`operations\dify-wslc\docker-compose.override.yaml`）と、実行中の環境（`dify\docker\`）の両方に反映済み。

## 4. 実行後の状態

**コンテナー（15 個が実行中）**

| コンテナー | 状態 |
| --- | --- |
| dify-api-1 / dify-db_postgres-1 / dify-redis-1 / elasticsearch / dify-sandbox-1 / dify-local_sandbox-1 | 実行中（healthy） |
| dify-api_websocket-1 / dify-worker-1 / dify-worker_beat-1 / dify-web-1 / dify-nginx-1 / dify-plugin_daemon-1 / dify-ssrf_proxy-1 / dify-agent_ssrf_proxy-1 / dify-agent_backend-1 | 実行中 |
| dify-init_permissions-1 | 終了（終了コード 0。正常） |

**公開しているポート（Windows の localhost だけ）：** 80、443（nginx）、5003（plugin_daemon のリモートデバッグ）、9200（Elasticsearch）

**名前付きボリューム（8 個）：** `dify_dify_db_postgres`、`dify_dify_redis`、`dify_dify_es01_data`、`dify_dify_app_storage`、`dify_dify_plugin_daemon`、`dify_dify_sandbox_dependencies`、`dify_dify_agent_local_sandbox_home`、`dify_dify_agent_local_sandbox_workspace`

**イメージ（合計約 9 GB）：** dify-api 2.83 GB、dify-plugin-daemon 1.75 GB、elasticsearch 1.24 GB、dify-agent-backend 940 MB、dify-sandbox 585 MB、dify-agent-local-sandbox 540 MB、dify-web 445 MB、postgres 292 MB、ubuntu/squid 205 MB、nginx 163 MB、redis 28 MB、busybox 4 MB

**PC に加えた変更（手順書の操作による）**

| 変更 | 内容 | 元に戻す方法 |
| --- | --- | --- |
| ユーザー環境変数 | `DIFY_WSLC_HOME=D:\Developments\dify-on-wslc` | `[Environment]::SetEnvironmentVariable('DIFY_WSLC_HOME', $null, 'User')` |
| 実行ポリシー | CurrentUser を `RemoteSigned`（PowerShell 7・5.1） | `Set-ExecutionPolicy -Scope CurrentUser -ExecutionPolicy Undefined` |
| PowerShell 7 のプロファイル | `$env:PATH = "$env:USERPROFILE\.local\bin;$env:PATH"` の 1 行を追加（ファイルを新規作成） | プロファイルからその行を削除する |
| プロジェクトフォルダ | `dify\`（Dify 1.20.0 の clone）、`dify\docker\.env`、`dify\docker\docker-compose.override.yaml` | `wslc compose down -v` の後に `dify` フォルダを削除する |

`.env` には、Agent のサンドボックス用のトークンが入っている。リポジトリにコミットしないこと（Dify の `.gitignore` の対象）。

## 5. 人が行う残りの作業

手順書で「人が操作する」と定めている作業。AI エージェントは実施していない。

チェック済みの項目は、利用者が実施し、AI エージェントがデータベースなどの状態で確認したもの（「8.」）。

- [x] ブラウザで `http://localhost/install` を開き、Dify の管理者アカウントを作成する
- [x] 「設定」→「モデルプロバイダー」で、埋め込みモデルを登録する（OpenRouter 経由の `openai/text-embedding-3-large`）。リランクモデルは未登録
- [x] プラグインをインストールする（`langgenius/openrouter:0.4.0`）
- [ ] プラグインのインストール時の通信が ssrf_proxy 経由だったことを、ログで確認する（その後のコンテナーの作り直しでログが消えたため未確認。経路自体は「8.」の試験通信で確認済み）
- [x] 「高品質」のナレッジを作成し、Elasticsearch のインデックスの設定に `kuromoji_tokenizer` が含まれることを確認する（手順書 6-2 の③）
- [x] 「検索テスト」で、検索方法を「ハイブリッド検索」にして日本語のクエリを試す（利用者が設定を保存せずに実施。「8.」の追記 2 を参照）。ナレッジに保存されている検索設定は「ベクトル検索」のまま
- [ ] ~~コードノード（sandbox）を使うワークフローを実行する~~（利用者の判断により、今回は対象外。sandbox コンテナー自体は healthy）
- [ ] Windows を再起動した後に、自動で復帰するか確認する（`restart: always`）
- [ ] 社内（Cisco SSE 環境）での確認（[検証結果](Dify-1.20.0-wslc-compose-verification-report.ja-JP.md) の 5 章）

## 6. 停止・削除のしかた

`D:\Developments\dify-on-wslc\dify\docker` で、【通常モード】の PowerShell から実行する。

```powershell
wslc compose stop        # 停止（データは残る）。再開は wslc compose start
wslc compose down        # コンテナーとネットワークを削除（データは残る）
wslc compose down -v     # データも含めてすべて削除（取り消せない）
```

## 7. 実行ログ

ログは scratchpad に保存している（PC の再起動などで消えることがある）。

- 初回の起動（`up -d`）：`up.log`
- `down` → `up -d`：`down-up.log`

## 8. 利用者による画面での動作確認（追記）

AI エージェントが環境を起動した後、利用者がブラウザで初期設定と動作確認を行い、「動いた」との報告を受けた。AI エージェントは、その結果を Dify のデータベース、Elasticsearch、コンテナーの状態から読み取って確認した。読み取りだけで、個人情報（メールアドレスなど）は表示していない。

**操作の経過**（時刻は日本時間）

| 時刻 | 操作 | 確認した状態 |
| --- | --- | --- |
| 09:36 | 管理者アカウントの作成（`/install`） | `/console/api/setup` → `{"step":"finished"}`。アカウント 1、ワークスペース 1 |
| 09:38 | プラグインのインストール | `langgenius/openrouter:0.4.0` |
| 09:41 | モデルプロバイダーの登録 | OpenRouter の認証情報が登録された |
| 09:45〜09:47 | ナレッジの作成と取り込み | ナレッジ 1 件（インデックス方法：「高品質」、埋め込み：`openai/text-embedding-3-large`）。ドキュメント 1 件が `completed`、193 チャンク |
| 09:53〜09:55 | チャットボット（チャットフロー）の作成と実行 | アプリ 2 件（`advanced-chat`）。ワークフローの実行 1 件が `succeeded`。実行されたノード：開始 → 知識検索 → LLM → 回答（すべて `succeeded`）。メッセージ 1 件 |
| 09:58 | 全コンテナーの作り直し | 15 個のコンテナーが作り直された（作成日時と起動日時が同じ）。AI エージェントの操作ではないので、利用者による `up -d` などと思われる。作り直しの後も、上のデータはすべて残っていた |

**この確認で分かったこと**

- **一連の処理が動いた：** ナレッジ検索から LLM、回答までの処理が成功した。このとき、次のことが実際に機能している。
  - plugin_daemon がプラグイン（OpenRouter）で外部の API を呼び出した
  - 埋め込みのベクトルと本文を Elasticsearch（`elasticsearch-ja`）に登録し、検索できた
- **kuromoji が使われている：** Elasticsearch のインデックス（`vector_index_..._node`）の設定に `kuromoji_tokenizer` が含まれていた。Dify が日本語のアナライザー（`ja_analyzer`）付きでインデックスを作ったことになる。
- **作り直しの後もデータが残る：** 09:58 の作り直しの後も、アカウント・プラグイン・認証情報・ナレッジ・アプリ・実行履歴が残っていた。名前付きボリュームに保存したデータが保たれることを、実際の利用データでも確認できた。
- **plugin_daemon の通信の経路：** 作り直しで ssrf_proxy のログが消えたため、インストール時の記録は残っていない。そこで、plugin_daemon のコンテナーから `https://openrouter.ai` に試験的に通信した。ssrf_proxy に `10.250.0.5 TCP_TUNNEL/200 CONNECT openrouter.ai:443` が記録され、プラグインの通信が ssrf_proxy を経由する経路になっていることを確認した。

**まだ確認していないこと**

- ナレッジに保存されている検索設定は「ベクトル検索」（`semantic_search`）のまま。ハイブリッド検索は、検索テストで（保存せずに）試して動作を確認した（追記 2）。
- コードノード（sandbox）を使うワークフローは、利用者の判断により今回は確認しない。

**追記 2（利用者からの報告と、環境の記録の確認）**

利用者から「プラグインをインストールでき、ハイブリッド検索もできた。コードノードはひとまず確認しない」と報告を受けた。

- **プラグインのインストール：** 完了を確認済み（`langgenius/openrouter:0.4.0`、09:38）。
- **コードノード：** 利用者の判断により、今回の確認の対象外とした。
- **ハイブリッド検索：** 利用者が「検索テスト」の画面で、検索方法を「ハイブリッド検索」に変えて（設定は保存せずに）日本語のクエリを試し、結果が返った。
  - Dify の記録には、09:48 の検索テストが 1 件（`source=hit_testing`）残っていた。保存しなかった検索方法は記録されない仕様のため、記録からはハイブリッドかどうかを判別できない。利用者の報告を正とした。
  - ナレッジに保存されている検索設定は「ベクトル検索」（`semantic_search`）のまま。チャットフローの「知識検索」ノードも、ウェイト設定でベクトル 1.0 / キーワード 0 のまま。チャットでもハイブリッド検索を使う場合は、どちらかを変更して保存する。
  - 補足として、AI エージェントが Elasticsearch に直接問い合わせ、ハイブリッド検索の全文検索の部分が kuromoji で動く状態であることを確認した（文書の中身は表示していない）。

| 確認項目 | 結果 |
| --- | --- |
| ナレッジのインデックスの本文フィールド（`page_content`）のアナライザー | `ja_analyzer`（kuromoji を使う Dify の日本語アナライザー） |
| 全文検索のクエリの解釈（`_validate/query?explain`） | 「東京都で開催されたイベントに参加しました」→ `page_content:東京 page_content:都 page_content:開催 page_content:イベント page_content:参加`（kuromoji で単語に分割され、助詞などが除かれる） |

## 9. 所要時間（実測）

手順書の「所要時間の目安」は、この実測をもとに見積もった。AI エージェントの作業は、コマンドを読んで入力する時間がほぼないため、人が実施する場合の作業時間は手順書の目安を参照する。

**AI エージェントによる実行（コマンドの実行時間）**

| 手順 | 実測 | 備考 |
| --- | --- | --- |
| 1 章 前提の確認・フォルダの登録 | 数秒 | |
| 2-1 `uv tool install "wslc-compose==0.7.1"` | 1 秒未満（既存ファイルとの衝突で停止） | 検証（隔離環境）では、Python の取得を含めて約 6 秒 |
| 3 章 `git clone` | 約 23 秒 | 約 190 MB |
| 4-3 `config` / dry-run | 数秒 | |
| 5 章 初回の `wslc compose up -d` | **約 24 分（1,439 秒）** | 大半はイメージ（合計約 9 GB）の取得。16 コンテナーの作成と、依存関係の待機を含む |
| 6 章 画面が応答するまで | `up -d` の終了から約 1〜2 分 | 起動直後は `/install` がタイムアウトした |
| 7 章 `stop` → `start` → API の応答確認 | 約 6 分（372 秒） | 応答を待つための 60 秒の待機を含む |
| 7 章 `down` | 約 4 分 20 秒（258 秒） | 16 コンテナーと 4 ネットワークの削除 |
| 7 章 `down` の後の `up -d` | 約 3 分 40 秒（約 222 秒） | イメージは取得済み。Elasticsearch のプラグインの再取得を含む。終了後、api の受け付け開始まで約 1 分 |
| 付録 G-5 の設定変更の反映（plugin_daemon だけを作り直し） | 1 分未満 | `wslc compose up -d` で、変更のあるコンテナーだけを作り直した |

**利用者による画面での操作（時刻は日本時間）**

| 操作 | 時刻 | 所要時間 |
| --- | --- | --- |
| 管理者アカウントの作成 → プラグインのインストール → モデルの登録 | 09:36 → 09:41 | 約 5 分 |
| ナレッジの作成と取り込み（文書 1 件、193 チャンク） | 09:45:22 → 09:47:24 | 約 2 分（取り込みの処理時間） |
| 検索テスト | 09:48 | — |
| チャットフローの作成と実行 | 09:53 → 09:55 | 約 2 分 |
| **管理者の作成からチャットの実行まで** | 09:36 → 09:55 | **約 20 分** |
