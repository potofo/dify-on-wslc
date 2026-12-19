![Dify 1.21.0 × wslc compose：PowerShell から wslc compose で Dify を起動する流れ](images/dify-wslc-header.ja-JP.svg)

# Dify 1.21.0 を wslc-compose で起動する手順（Windows ネイティブ）

対象：Windows 11 で、WSL コンテナー（`wslc`）を使って Dify 1.21.0 を起動する人
前提バージョン：WSL 3.0.5.0 / wslc-compose 0.7.2 / Dify 1.21.0
背景と調査結果：[research/wslc-compose-support-and-dify-1.20.0-feasibility.ja-JP.md](../research/wslc-compose-support-and-dify-1.20.0-feasibility.ja-JP.md)（1.20.0 時点の調査）

> **検証状況（2026-12-19）：** Dify 1.20.0（wslc-compose 0.7.1）にて全章のドライラン検証（[検証結果](Dify-1.20.0-wslc-compose-verification-report.ja-JP.md)）および検証機での実起動・画面での初期設定・プラグイン・日本語ナレッジ・チャット・ハイブリッド検索・データの保持まで確認済み（[実行結果](Dify-1.20.0-wslc-compose-execution-report.ja-JP.md)）。Dify 1.21.0 についても `docker/` の差分確認、`docker-compose.override.yaml` の更新（`worker_external_agents` 対応）、wslc-compose 0.7.2 での `config` / `--dry-run up -d` の検証（バインドマウント 5 件・コンテナー 16 個・`VECTOR_STORE=elasticsearch-ja`・`1.21.0` / `0.6.17-local` イメージ）、および検証機での実起動の検証を完了している。**Cisco SSE 環境での動作は未確認。**

本書は、人が読んで実行するほか、**自律型 AI エージェントが自動で実行することもできる** ように設計している（「自律型 AI エージェントによる自動実行」の章を参照）。

本書では、Docker Compose の `docker compose` に相当する **`wslc compose`** コマンドで Dify を操作する。セットアップと日常の操作を自動化する便利スクリプト（`setup.cmd` / `dify.cmd`）は、付録 F で紹介する。

## これから作る環境

本書の手順を終えると、次の環境ができる。

![これから作る環境：Windows 側の PowerShell から wslc compose でセッション VM 内にコンテナーを作る。コンテナーは固定サブネットのネットワークにつながり、データは名前付きボリュームに置く。Windows のフォルダは設定ファイル 5 件だけを共有し、nginx のポート 80 を Windows に公開する](images/architecture.ja-JP.svg)

図の見方：

- **左（Windows 11）：** 利用者が操作する側。【通常モード】の PowerShell で `wslc compose` を実行してコンテナーを作り、ブラウザで `http://localhost/` を開いて Dify を使う。プロジェクトフォルダ（`$env:DIFY_WSLC_HOME`）には、Dify 本体と、本書で追加する設定ファイル（`.env` と override）を置く。
- **右（wslc のセッション VM）：** Dify が実際に動く場所。Windows に組み込まれた WSL の Linux 環境で、Docker Desktop や Ubuntu などのディストリビューションは使わない。
  - **コンテナー：** Dify は、nginx、web、api、worker、DB、Elasticsearch など 15 個のコンテナーで動く。
  - **ネットワーク：** コンテナーは、社内のネットワークと重ならないアドレス帯（`10.250.x.x`）につながる。ssrf_proxy が外部への通信を中継する（付録 G）。
  - **名前付きボリューム：** DB やアップロードしたファイルなどのデータは、VM の仮想ディスクに保存される。Windows のフォルダには保存されない。
- **左右の矢印：** コンテナーを作る操作（作成）、nginx のポート 80 を Windows に公開する経路、Windows のフォルダから設定ファイル 5 件を共有する経路を表す。

設計の詳細（override で何を変えているか、なぜ変えているか）は、付録 D に書いてある。

## 全体の流れ

![全体の流れ：0 フォルダの登録 → 1 ツールの導入 → 2 Dify の取得 → 3 設定ファイルの配置（ここまで初回のみ）→ 4 起動・確認](images/overview-steps.ja-JP.svg)

> **この章は概要です。ここに書いたコマンドは、貼り付けて実行しないでください。** 実際の作業は「前提条件」を確認したうえで、1 章から順に行います。各章には、PowerShell を開き直すタイミングや、途中で結果を確かめる手順が含まれています。

| 手順 | やること | 主なコマンド | 詳細 | 頻度 |
| --- | --- | --- | --- | --- |
| 0 | プロジェクトフォルダを環境変数に登録する | `$env:DIFY_WSLC_HOME` | 1-2 | 初回のみ |
| 1 | uv と wslc-compose を導入し、実行ポリシーと PATH を設定する | `uv tool install`、`wslc compose version` | 2 章 | 初回のみ |
| 2 | Dify 1.21.0 を取得する | `git clone ... dify` | 3 章 | 初回のみ |
| 3 | override をコピーし、`.env` を作成して、設定を確認する | `wslc compose config` | 4 章 | 初回のみ |
| 4 | 起動して、ブラウザで開く | `wslc compose up -d` | 5・6 章 | 毎回 |

- 作業はすべて **【通常モード】の PowerShell** で行う（モードの見分け方は「前提条件」の「PowerShell の起動方法」）。【管理者モード】が必要になるのは、WSL の更新（1-1）とトラブル時の対処（付録 E）だけ。
- 起動した後の操作（停止、ログの確認など）は 7 章を参照。完成形の構成は「これから作る環境」の図のとおり。
- 手順 3（4 章）を自動化する便利スクリプト（`setup.cmd`）もある（付録 F）。前提ソフトウェアの確認も行う。

### 所要時間の目安

初めて導入する場合、**合計で約 1 時間 30 分**を見込む。このうち約 25 分は、イメージの取得を待つ時間である（その間は別の作業をしてよい）。

| 手順 | 内容 | 人の作業 | 待ち時間 | 根拠（検証機での実測など） |
| --- | --- | --- | --- | --- |
| — | 前提条件を読み、確認する | 約 10 分 | — | 本書を読む時間 |
| 0（1 章） | 前提の確認、プロジェクトフォルダの登録 | 約 5 分 | — | コマンドは数秒で終わる |
| 1（2 章） | uv と wslc-compose の導入、実行ポリシー、PATH | 約 10 分 | 約 1 分 | wslc-compose の導入は、Python の取得を含めて約 6 秒。PowerShell の開き直しが 2 回ある |
| 2（3 章） | Dify の取得 | 約 2 分 | 約 1 分 | `git clone` が約 25 秒（約 190 MB） |
| 3（4 章） | override のコピー、`.env` の作成、設定の確認 | 約 5 分 | — | `config` と dry-run は数秒 |
| 4（5 章） | 起動 | 約 1 分 | **約 25 分** | 初回の `up -d` が約 24 分。大半はイメージ（合計約 9 GB）の取得で、回線の速さによって大きく変わる |
| 4（6 章） | 動作確認（コンテナー、サブネット、kuromoji） | 約 5 分 | 約 2 分 | 起動直後は、画面が応答するまで 1〜2 分かかる |
| 4（6 章・6-2） | 画面での初期設定（管理者の作成、プラグインとモデルの登録、ナレッジの作成、チャットとハイブリッド検索の確認） | 約 20〜30 分 | — | 利用者の実施で、管理者の作成からチャットの実行まで約 20 分。ナレッジの取り込みは、文書 1 件（193 チャンク）で約 2 分。文書の量で変わる |
| **合計** | | **約 60 分** | **約 30 分** | |

2 回目以降の目安：

| 操作 | 所要時間 | 根拠 |
| --- | --- | --- |
| 起動（`wslc compose up -d`。イメージは取得済み） | 数分〜約 4 分。さらに、画面が応答するまで 1〜2 分 | `down` の後の `up -d` が約 3 分 40 秒（Elasticsearch のプラグインの取得を含む） |
| 停止 → 再開（`stop` → `start`） | 約 5〜6 分 | 実測で約 6 分（API の応答確認を含む） |
| 削除（`down`。データは残る） | 約 4〜5 分 | 実測で約 4 分 20 秒 |

注意点：

- **イメージの取得時間は、回線の速さで大きく変わる。** 合計約 9 GB を取得する。多人数のハンズオンで同時に取得すると、社内回線の負荷が大きくなる。
- **含まれていない時間：** WSL の更新（【管理者モード】）、社内ネットワーク向けの設定（付録 G。ネットワーク管理者との調整を含む）、トラブルの対処。
- **便利スクリプトを使う場合：** 手順 3（4 章）の作業は、`setup.cmd` の実行（1 分程度）に置き換えられる（付録 F）。手順 0〜2 は短縮されない。
- 上の表は、検証機（Windows 11、CPU 16 コア、VM のメモリ 25 GiB）での実測と、利用者による画面操作の実績から見積もった目安である。

## 自律型 AI エージェントによる自動実行

本書は、人が読んで実行するだけでなく、**自律型 AI エージェント（Claude Code などのコーディングエージェント）が本書を読み、PowerShell のコマンドを順に実行して導入できる** ように設計している。本書の検証（[検証結果](Dify-1.20.0-wslc-compose-verification-report.ja-JP.md)）も、AI エージェントが本書のコマンドを実行して行った。

### 自動実行できるようにしている点

| 設計 | 内容 |
| --- | --- |
| パスを固定しない | 書き換えが必要なのは、1-2 の最初の `cd` だけ。以降は `"$env:DIFY_WSLC_HOME\..."` の形なので、コマンドをそのまま実行できる |
| 対話なしで完結する | `.env` の作成（トークン生成を含む）、override のコピー、設定の確認は、入力を求めない PowerShell のコマンドで書いてある |
| 結果を機械的に判定できる | 各章の確認に、期待する出力を明記している（例：`Test-Path` が `True`、`wslc compose version` が `wslc-compose 0.7.2`、マウントの `Count` が 5、`-e VECTOR_STORE=elasticsearch-ja` を含む、`"Subnet": "10.250.0.0/24"`） |
| 実行前に影響を確かめられる | `wslc compose --dry-run ...` で、実際に実行される wslc のコマンドを、何も変更せずに確認できる。ただし、すでにコンテナーが動いているときも、全コンテナーの作成計画を表示する（実際には変更のあるものだけが作り直される）。初回の確認と、生成されるコマンドの内容の確認に使う |
| やり直しても壊れない | `wslc compose up -d` は、変更のないコンテナーをそのまま残す。`setup.cmd` は既存の `.env` を保持する（足りない設定の行だけを追記する）。`wslc compose config` は何も変更しない |
| 終了コードで成否が分かる | wslc-compose と `setup.cmd` / `dify.cmd` は、失敗すると終了コード 1 を返す（`$LASTEXITCODE`） |
| 失敗時の判断材料がある | 付録 E に、エラーメッセージと対処を対応づけて書いてある |

### AI エージェントが実行するときの決まり

人向けの手順のうち、次の箇所は AI エージェント向けに読み替える（どれも、検証機の AI エージェントのシェルで動作を確認済み）。

- **「PowerShell を閉じて、【通常モード】で開き直す」**（2-1、2-3）：エージェントはシェルを開き直せないことがある。代わりに、同じシェルで PATH を読み込み直す。

  ```powershell
  $env:PATH = [Environment]::GetEnvironmentVariable('Path','Machine') + ';' + [Environment]::GetEnvironmentVariable('Path','User')
  if (Test-Path $PROFILE) { . $PROFILE } else { $env:PATH = "$env:USERPROFILE\.local\bin;$env:PATH" }
  ```

  `$env:DIFY_WSLC_HOME` も、新しく起動したシェルには反映されないことがある。各コマンドの前に値を確認し、空なら 1-2 の 2 行（`$env:DIFY_WSLC_HOME = ...`）をやり直す。
- **確認を求めるコマンド：** `Set-ExecutionPolicy`（2-2）は `-Force` を付けて実行する（`Y` の入力を求められないようにする）。
- **終わらないコマンドを使わない：** `wslc compose up` には必ず `-d` を付ける。ログは `wslc compose logs -n 200 <サービス>` のように件数を指定して取得する（`-f` は終わらない）。
- **権限：** 【通常モード】（管理者権限のないシェル）で実行する。【管理者モード】のシェルで実行すると、別の wslc セッションに作られてしまう（「前提条件」の「PowerShell の起動方法」）。
- **確認しながら進む：** 各章の確認コマンドで、期待する出力と一致することを確かめてから次の章に進む。一致しない場合は、付録 E を参照する。それでも解決しなければ、作業を止めて人に報告する。

### 人が判断・操作する必要がある箇所

次の箇所は、AI エージェントが自分の判断で実行してはいけない。人に確認するか、人が操作する。

| 箇所 | 理由 |
| --- | --- |
| 【管理者モード】が必要な操作（1-1 の `wsl --update`、付録 E の `Restart-Service WslService`） | UAC の承認が必要。PC 全体の WSL に影響する |
| `wslc compose down -v`、`wsl --shutdown` | データの削除や、PC 上の WSL・コンテナーの停止を伴う。取り消せない |
| 実行ポリシーと PowerShell のプロファイルの変更（2-2、2-3） | 利用者の PC の設定を恒久的に変える。事前に了承を得る |
| 社内ネットワークに関わる値（付録 G のサブネット、許可リスト、社内プロキシのホスト名・認証情報） | 社内の情報が必要で、セキュリティに関わる。人から値を受け取る |
| Dify の画面での操作（6 章の管理者アカウントの作成、モデルプロバイダーの API キー、ナレッジの設定） | ブラウザでの操作と、認証情報の入力が必要 |
| 社内ポリシーへの適合の判断（WSL の利用許可など） | 組織としての判断が必要 |

> 便利スクリプトの `dify.cmd down -v` は、`DELETE` の入力を求めるので、AI エージェントが誤って実行しても止まる（付録 F）。一方、`wslc compose down -v` は確認なしで実行される。

## 前提条件

### 利用者が用意するソフトウェア

| # | ソフトウェア | 必要なバージョン | 用途 | 入手方法 | 検証済みのバージョン |
| --- | --- | --- | --- | --- | --- |
| 1 | **Windows 11** | — | 実行環境 | — | 10.0.26300 |
| 2 | **WSL（`wslc.exe` を含む）** | **3.0.5 以上** | コンテナーの実行 | `wsl --update`（社内端末では情シスの配布に従う） | 3.0.5.0 |
| 3 | **git** | 2.x | Dify の取得とバージョンアップ | 導入済みの前提 | 2.43.0 |
| 4 | **uv** | 0.11 以上 | wslc-compose の導入と、その実行に必要な Python の自動取得 | `winget install --id astral-sh.uv -e`（2 章） | 0.11.11 |

- WSL が 3.0.5 未満だと、`restart: always`（Windows 再起動後の自動復帰）が効かない。
- uv は単体の実行ファイルで、管理者権限は不要。**Python を自分でインストールする必要はない。**

### uv が自動で入れるもの（利用者は意識しない）

| ソフトウェア | バージョン | 補足 |
| --- | --- | --- |
| wslc-compose | **0.7.2 に固定** | compose ファイルを wslc のコマンドに変換して実行するツール（個人の開発者が中心のオープンソースのプロジェクト、MIT ライセンス。2026 年 12 月 19 日時点の最新版）。`wslc compose` / `wslc-compose` コマンドを提供する |
| Python | uv が自動で選択（検証時は 3.14.4） | PC に Python がなくても、uv が専用のものを取得する。既存の Python には影響しない |
| PyYAML | 6.0.x | wslc-compose が使うライブラリ |

### Windows に標準で入っているもの

| ソフトウェア | 用途 |
| --- | --- |
| winget（アプリ インストーラー） | uv の導入 |
| PowerShell（5.1 または 7） | 本手順の操作。実行ポリシーは RemoteSigned を推奨（2-2） |
| ブラウザ | Dify の画面の表示 |

### その他の条件

- **通信：** 初回に次の宛先へアクセスする。社内プロキシの環境では、事前に疎通を確認すること。
  - GitHub：Dify の取得と、uv による Python の取得
  - PyPI：wslc-compose の取得
  - コンテナーレジストリ：Docker Hub、docker.elastic.co
  - Elasticsearch のプラグイン配布元：artifacts.elastic.co（日本語解析プラグインの取得。Elasticsearch のコンテナーを作るたびに取得する）
- **マシン：** 空きディスク 20 GB 以上（イメージとデータ）。メモリは 8 GiB 以上を推奨（Dify 公式の最小要件は CPU 2 コア、メモリ 4 GiB。これに加えて、Elasticsearch に最大 2 GiB を割り当てる）。
- **ポート：** 80 / 443 / 5003 / 9200（Elasticsearch）が空いていること。80 / 443 / 5003 は変更できる（付録 A）。
- **社内ネットワークのアドレス帯：** Dify のコンテナー用ネットワークには、`10.250.0.0/24` 〜 `10.250.5.0/24` を割り当てる（override で固定）。社内でこの帯域を使っている場合は、事前に変更する（付録 G）。特に、Cisco Secure Client などの VPN クライアントを使っていて、社内で `172.16.0.0/12` を使っている環境では、付録 G を必ず読むこと。
- **社内プロキシ（Cisco SSE 環境など）：** 社内のプロキシを経由しないと、イントラ内のエンドポイント（Azure OpenAI / Microsoft Foundry のプライベートエンドポイントなど）やインターネットに出られない環境では、社内プロキシのホスト名・ポート・認証方式をネットワーク管理者に確認しておく（付録 G-6）。
- **権限：** 作業はすべて **【通常モード】の PowerShell** で行う。【管理者モード】が必要なのは、WSL の更新（1 章）とトラブル時の対処（付録 E）の 2 か所だけで、本書ではその都度明記する。

### PowerShell の起動方法（【通常モード】と【管理者モード】）

本書では、PowerShell の起動方法を次の 2 つで書き分ける。**特に指定がなければ【通常モード】** で開く。

| 表記 | 意味 | 開き方 |
| --- | --- | --- |
| **【通常モード】** | 一般ユーザーの権限で動く PowerShell | スタートメニューで「PowerShell」（または「ターミナル」）を検索し、**そのままクリック** して開く |
| **【管理者モード】** | 管理者の権限で動く PowerShell | スタートメニューで「PowerShell」（または「ターミナル」）を検索し、**右クリック →「管理者として実行」**。「このアプリがデバイスに変更を加えることを許可しますか？」と表示されたら「はい」 |

見分け方：

- **ウィンドウのタイトル：** 【管理者モード】では、タイトルの先頭に「管理者:」と表示される。【通常モード】では表示されない。
- **コマンドで確認する：** 次のコマンドで `False` と表示されれば【通常モード】、`True` なら【管理者モード】。

  ```powershell
  ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
  ```

> **なぜモードを区別するのか：** wslc のセッションは「Windows ユーザー × 管理者権限の有無」ごとに分かれる。【管理者モード】で起動したコンテナーは、【通常モード】の PowerShell からは見えない（逆も同じ）。【管理者モード】で Dify を操作してしまうと、「コンテナーが消えた」「ポートが使えない」といった混乱の原因になる。Dify の操作は、最初から最後まで【通常モード】で行うこと。【管理者モード】の PowerShell は、指定された作業が終わったらすぐに閉じる。

> PowerShell 5.1（「Windows PowerShell」）と PowerShell 7（「PowerShell 7」）のどちらを使ってもよい。Windows Terminal（「ターミナル」）で開いた場合も同じ。

### フォルダ構成（完成形）

このプロジェクト（`operations` フォルダなどが入ったフォルダ）は、どこに置いてもよい。本書では、このフォルダを **プロジェクトフォルダ** と呼び、1-2 で環境変数 `DIFY_WSLC_HOME` に登録する。以降のコマンドは `"$env:DIFY_WSLC_HOME\..."` の形で書いてあるので、そのままコピー＆ペーストで実行できる。

```text
<プロジェクトフォルダ>\                ← $env:DIFY_WSLC_HOME（例：D:\work\dify-on-wslc）
├─ dify\                              ← Dify 1.21.0（git clone。中身は変更しない）
│  └─ docker\                         ← wslc compose を実行するフォルダ
│     ├─ docker-compose.yaml          ← Dify 本体（変更しない）
│     ├─ .env                         ← 4 章で作成（Dify の .gitignore の対象）
│     └─ docker-compose.override.yaml ← 4 章でコピー（Dify の .gitignore の対象）
├─ operations\
│  ├─ Dify-wslc-compose-setup-guide.ja-JP.md（本書）
│  └─ dify-wslc\
│     ├─ docker-compose.override.yaml ← override の原本（付録 D）
│     └─ setup.cmd / dify.cmd など     ← 便利スクリプト（付録 F）
└─ research\
```

## 1. 前提の確認とプロジェクトフォルダの登録

### 1-1. 前提の確認

**【通常モード】** の PowerShell を開いて実行する。

```powershell
wsl --version     # 「WSL バージョン: 3.0.5.0」以上
git --version
Get-NetTCPConnection -State Listen -LocalPort 80,443,5003,9200 -ErrorAction SilentlyContinue   # 何も表示されなければ空いている
```

- WSL が 3.0.5 未満の場合は、**【管理者モード】** の PowerShell を開いて `wsl --update` を実行し、終わったらその PowerShell を閉じる（社内端末では情シスの配布手順に従う）。以降の作業は【通常モード】に戻って行う。
- ポートが使用中の場合は、付録 A を参照する。

### 1-2. プロジェクトフォルダを環境変数に登録する（初回のみ）

プロジェクトフォルダの場所を、環境変数 `DIFY_WSLC_HOME` に登録する。以降の手順は、すべてこの環境変数を使って書いてある。

1. **【通常モード】** の PowerShell で、プロジェクトフォルダ（`operations` フォルダがあるフォルダ）に移動する。ここだけは、自分の環境のパスに書き換えて実行する。

   ```powershell
   cd D:\work\dify-on-wslc     # ← 自分のプロジェクトフォルダに書き換える
   ```

   > エクスプローラーでプロジェクトフォルダを開き、何もないところを右クリック →「ターミナルで開く」でもよい（【通常モード】で、そのフォルダが開いた状態になる）。

2. 現在のフォルダ（カレントパス）を、環境変数に登録する。ここからはコピー＆ペーストで実行できる。

   ```powershell
   $env:DIFY_WSLC_HOME = (Get-Location).Path
   [Environment]::SetEnvironmentVariable('DIFY_WSLC_HOME', $env:DIFY_WSLC_HOME, 'User')
   ```

   - 1 行目は、今開いている PowerShell で使えるようにする。
   - 2 行目は、ユーザーの環境変数として保存し、次に開く PowerShell でも使えるようにする（管理者権限は不要）。

3. 正しく登録できたか確認する。

   ```powershell
   $env:DIFY_WSLC_HOME                                                                 # プロジェクトフォルダのパスが表示される
   Test-Path "$env:DIFY_WSLC_HOME\operations\dify-wslc\docker-compose.override.yaml"   # True と表示されればよい
   ```

   `False` の場合は、移動先のフォルダが違う。1 からやり直す。

注意点：

- PowerShell を開き直したら、`$env:DIFY_WSLC_HOME` でパスが表示されることを確認する。何も表示されない場合は、ターミナル（Windows Terminal）のウィンドウをすべて閉じてから開き直す（開いたままのターミナルには、新しい環境変数が反映されないことがある）。
- パスに空白や日本語が含まれていてもよい。本書のコマンドは `"..."` で囲んであるので、そのまま動く。
- プロジェクトフォルダを移動した場合は、1-2 をやり直す。登録を消すには、`[Environment]::SetEnvironmentVariable('DIFY_WSLC_HOME', $null, 'User')` を実行する。

## 2. ツールの導入（初回のみ）

2 章はすべて **【通常モード】** の PowerShell で行う。社内端末のように、【管理者モード】を開くときに別の管理者アカウントの ID・パスワードを入力する環境では、【管理者モード】で行った導入や設定はそのアカウント側に保存される。その場合、普段の【通常モード】では使えない。

### 2-1. uv と wslc-compose

```powershell
winget install --id astral-sh.uv -e
```

**PowerShell を閉じて、【通常モード】で開き直す**（uv を PATH に反映させるため）。

```powershell
uv tool install "wslc-compose==0.7.2"
uv tool update-shell
```

- 初回は、uv が Python（約 60 MB）を自動で取得する。
- `wslc-compose` と `wslc` の 2 つのコマンドが `%USERPROFILE%\.local\bin` に入る。この `wslc` は、`wslc compose ...` を wslc-compose に渡し、それ以外のサブコマンドを本物の `C:\Program Files\WSL\wslc.exe` にそのまま渡すラッパーである。
- winget が使えない端末では、uv の公式インストーラー（`irm https://astral.sh/uv/install.ps1 | iex`）を使う。
- **すでに uv がある場合：** `winget install` は不要（`uv --version` が 0.11 以上ならよい）。
- **`error: Executables already exist: wslc-compose.exe, wslc.exe` と表示された場合：** pipx などで、wslc-compose をすでに入れている。`wslc-compose --version` が `wslc-compose 0.7.2` なら、そのまま使ってよい（2-1 の残りは不要）。別のバージョンなら、元の方法でアンインストールするか（pipx なら `pipx uninstall wslc-compose`）、`uv tool install --force "wslc-compose==0.7.2"` で上書きする。上書きすると、元のツール（pipx など）の管理情報と実際のファイルが食い違うので、アンインストールを推奨する。

### 2-2. PowerShell の実行ポリシーを RemoteSigned にする

次の 2-3 で使う PowerShell のプロファイルもスクリプトなので、実行ポリシーが既定の `Restricted` のままでは読み込まれない。今後の開発でスクリプトを扱うためにも、**現在のユーザーだけ** を RemoteSigned にする。

**RemoteSigned とは：** 自分の PC で作ったスクリプトや、git で取得したスクリプトは、そのまま実行できる。インターネットからダウンロードしたスクリプトは、デジタル署名がなければ実行しない。

1. 現在の設定を確認する。

   ```powershell
   Get-ExecutionPolicy -List
   ```

   - `MachinePolicy` または `UserPolicy` に `Undefined` 以外の値が表示された場合は、グループポリシー（情シス）で管理されている。自分では変えられないので、2-3 の「プロファイルを使わない方法」をとる。RemoteSigned が必要なら情シスに相談する。
   - `CurrentUser` がすでに `RemoteSigned` なら、この手順は不要。

2. 現在のユーザーに RemoteSigned を設定する。**【通常モード】のまま実行する**（`-Scope CurrentUser` は管理者権限が不要）。

   ```powershell
   Set-ExecutionPolicy -Scope CurrentUser -ExecutionPolicy RemoteSigned
   ```

   確認を求められたら `Y` を入力する。

3. 設定を確認する。

   ```powershell
   Get-ExecutionPolicy     # RemoteSigned と表示されればよい
   ```

注意点：

- **Windows PowerShell 5.1 と PowerShell 7 は設定が別。** 両方を使う場合は、それぞれのシェルで 2 を実行する（5.1 はレジストリに、7 は `ドキュメント\PowerShell\powershell.config.json` に保存される）。
- **インターネットからダウンロードした `.ps1` は実行できない。** メールの添付や、ブラウザでダウンロードした zip から取り出したファイルが該当する（git で取得したファイルは該当しない）。内容を確認したうえで、`Unblock-File` で解除する（例：`Get-ChildItem .\operations\dify-wslc\*.ps1 | Unblock-File`）。
- `Unrestricted` や `Bypass` を恒久的に設定しないこと（署名のないダウンロードスクリプトも実行されてしまう）。
- 元に戻すには、`Set-ExecutionPolicy -Scope CurrentUser -ExecutionPolicy Undefined` を実行する。

### 2-3. `wslc compose` を使えるようにする

Windows では、システムの PATH にある本物の `C:\Program Files\WSL\wslc.exe` が、ユーザーの PATH にある wslc-compose のラッパー（`%USERPROFILE%\.local\bin\wslc.exe`）より先に見つかる。そのままでは `wslc compose` が「認識されないコマンド: 'compose'」になるので、PowerShell のプロファイルでラッパーを先頭に置く。

```powershell
if (-not (Test-Path $PROFILE)) { New-Item -ItemType File -Force $PROFILE | Out-Null }
Add-Content $PROFILE '$env:PATH = "$env:USERPROFILE\.local\bin;$env:PATH"'
```

**PowerShell を閉じて、【通常モード】で開き直し**、確認する。

```powershell
wslc compose version
# wslc 3.0.5.0
# wslc-compose 0.7.2
$env:DIFY_WSLC_HOME
# プロジェクトフォルダのパス（1-2 で登録したもの）が表示される。何も表示されなければ 1-2 の注意点を参照
```

- ラッパーは `compose` 以外のサブコマンド（`wslc list`、`wslc images` など）を本物の `wslc.exe` にそのまま渡すので、他の使い方には影響しない。
- **プロファイルを使わない方法：** 実行ポリシーを変えられない場合は、PowerShell を開くたびに `$env:PATH = "$env:USERPROFILE\.local\bin;$env:PATH"` を実行する。または、`wslc compose` の代わりに `wslc-compose` と書く（`wslc-compose up -d` のように、常に同じように動く）。

## 3. Dify の取得（初回のみ）

**【通常モード】** の PowerShell で実行する（3 章以降も、特に指定がなければすべて【通常モード】）。

```powershell
cd "$env:DIFY_WSLC_HOME"
git clone -c core.autocrlf=false --depth 1 --branch 1.21.0 https://github.com/langgenius/dify.git dify
git -C dify describe --tags     # 1.21.0
```

- `core.autocrlf=false` は、シェルスクリプトや設定ファイルの改行を LF のまま保つため（コンテナーの中で Linux が読むファイルなので）。
- 約 190 MB。

## 4. 設定ファイルの配置（初回のみ）

Dify のファイルは変更せず、`dify\docker\` に次の 2 つのファイルを追加する。どちらも Dify の `.gitignore` の対象なので、Dify の更新の影響を受けない。

### 4-1. override ファイルのコピー

```powershell
cd "$env:DIFY_WSLC_HOME\dify\docker"
Copy-Item ..\..\operations\dify-wslc\docker-compose.override.yaml .\docker-compose.override.yaml
```

`docker-compose.override.yaml` は、Dify 標準の `docker-compose.yaml` に重ねて読み込まれる差分の設定ファイルである（Docker Compose と同じ仕組み）。主に次のことを行う。詳しくは付録 D。

- DB などのデータを名前付きボリュームに移し、Windows フォルダのマウントを 26 件から 5 件に減らす。
- `.env` で選んだベクトルストア（`VECTOR_STORE`）を、api や worker に確実に渡す。
- wslc の環境で Elasticsearch が動くように調整する。
- Dify のネットワークに、社内と重なりにくいアドレス帯（`10.250.0.0/24` 〜）を固定で割り当てる（付録 G）。
- 社内の API などを呼ぶための SSRF プロキシの許可リストを、`.env` から渡せるようにする（付録 G）。
- plugin_daemon（プラグインの実行環境）の外部通信を、ssrf_proxy 経由にする（Dify 標準では直接通信している。付録 G-5）。
- `.env` に社内プロキシを指定すると、ssrf_proxy の上位に社内プロキシを置く多段プロキシにする（Cisco SSE 環境で、イントラ内の Azure OpenAI / Microsoft Foundry などに接続するため。付録 G-6）。

> **社内で `10.250.x.x` を使っている場合：** 起動する前に、`dify\docker\docker-compose.override.yaml` の末尾の `networks:` セクションで、サブネットを空いている帯域に書き換える（付録 G-2）。

### 4-2. .env の作成

`.env.example` をもとに、次の 7 つを設定する。BOM なし・LF で書き出す。

- Agent のローカルサンドボックス用トークン（32 バイトの乱数を 16 進数にしたもの）
- 起動するサービスの組み合わせ（ベクトルストアを Weaviate から日本語対応の Elasticsearch に替える）
- ベクトルストアの種類
- プロジェクト名
- アップロードできるファイルの大きさの上限（Dify の既定の 15 MB を 500 MB に上げる）
- 一度にアップロードできるファイルの数（Dify の既定の 5 件を 20 件に増やす）
- ログの時刻のタイムゾーン（Dify の既定の UTC を日本時間にする）

```powershell
cd "$env:DIFY_WSLC_HOME\dify\docker"
$bytes = New-Object byte[] 32
[Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($bytes)
$token = -join ($bytes | ForEach-Object { $_.ToString('x2') })
$lines = (Get-Content .\.env.example) `
    -replace '^DIFY_AGENT_LOCAL_SANDBOX_AUTH_TOKEN=.*$', "DIFY_AGENT_LOCAL_SANDBOX_AUTH_TOKEN=$token" `
    -replace '^COMPOSE_PROFILES=.*$', 'COMPOSE_PROFILES=elasticsearch-ja,postgresql,collaboration'
$lines += '', '# Vector store: Elasticsearch with the Japanese analyzer (kuromoji)', 'VECTOR_STORE=elasticsearch-ja'
$lines += '', '# Compose project name (otherwise the folder name "docker" is used)', 'COMPOSE_PROJECT_NAME=dify'
$lines += '', '# Upload size limit for documents in MB (Dify default: 15) and the matching nginx request limit', 'UPLOAD_FILE_SIZE_LIMIT=500', 'NGINX_CLIENT_MAX_BODY_SIZE=550M'
$lines += '', '# Number of files that can be uploaded at once (Dify default: 5)', 'UPLOAD_FILE_BATCH_LIMIT=20'
$lines += '', '# Time zone of api/worker log timestamps (Dify default: UTC)', 'LOG_TZ=Asia/Tokyo'
[IO.File]::WriteAllText("$PWD\.env", (($lines -join "`n") + "`n"))
Select-String -Path .\.env -Pattern '^(COMPOSE_PROFILES|DIFY_AGENT_LOCAL_SANDBOX_AUTH_TOKEN|VECTOR_STORE|COMPOSE_PROJECT_NAME|UPLOAD_FILE_SIZE_LIMIT|NGINX_CLIENT_MAX_BODY_SIZE|UPLOAD_FILE_BATCH_LIMIT|LOG_TZ)='
```

次の 8 行が表示されればよい：`COMPOSE_PROFILES=elasticsearch-ja,postgresql,collaboration`、64 桁のトークン、`VECTOR_STORE=elasticsearch-ja`、`COMPOSE_PROJECT_NAME=dify`、`UPLOAD_FILE_SIZE_LIMIT=500`、`NGINX_CLIENT_MAX_BODY_SIZE=550M`、`UPLOAD_FILE_BATCH_LIMIT=20`、`LOG_TZ=Asia/Tokyo`。

- `COMPOSE_PROFILES`：起動するオプションのサービス。`elasticsearch-ja`（日本語の形態素解析器 kuromoji を入れた Elasticsearch）、`postgresql`、`collaboration`（共同編集）。Dify 標準の `weaviate` は使わない。
- `VECTOR_STORE`：Dify がナレッジの保存と検索に使うベクトルストア。`elasticsearch-ja` にすると、Dify は日本語用のアナライザー（kuromoji で単語に分割し、活用形を基本形にそろえ、助詞などを除く）を設定したインデックスを作る。全文検索とハイブリッド検索の両方が使える。
- `COMPOSE_PROJECT_NAME`：プロジェクト名。コンテナー名は `dify-api-1`、ボリューム名は `dify_dify_db_postgres` のようになる。指定しないとフォルダ名の `docker` になり、他のプロジェクトと衝突しやすい。
- `UPLOAD_FILE_SIZE_LIMIT`：ナレッジやチャットにアップロードできる文書ファイル 1 件の上限（MB）。Dify の既定は 15 で、それより大きい PDF などを取り込めない。
- `NGINX_CLIENT_MAX_BODY_SIZE`：入口の nginx が受け付けるリクエストの上限（Dify の既定は 100M）。`UPLOAD_FILE_SIZE_LIMIT` より少し大きくしておく（送信データの区切りなどの分）。この値は wslc-compose 0.7.2 では `.env` に書いても効かないため、override が nginx に渡している（付録 A-4）。
- `UPLOAD_FILE_BATCH_LIMIT`：ナレッジに一度にアップロードできるファイルの数。Dify の既定は 5 で、研修で資料をまとめて取り込むときに足りない。
- `LOG_TZ`：api と worker のログに出る時刻のタイムゾーン。Dify の既定は UTC。日本時間にしておくと、操作した時刻とログを照らし合わせやすい。

> `COMPOSE_PROFILES` と `VECTOR_STORE` は必ず組で変える。`VECTOR_STORE` だけを変えると、Dify は存在しない Elasticsearch に接続しようとして失敗する。

### 4-3. 設定の確認（コンテナーは起動しない）

```powershell
cd "$env:DIFY_WSLC_HOME\dify\docker"
wslc compose config > $null
wslc compose --dry-run up -d 2>&1 | Select-String ' -v ' | ForEach-Object { [regex]::Matches($_, ' -v (\S+)') } | ForEach-Object { $_.Groups[1].Value } | Where-Object { $_ -match '^[A-Za-z]:\\' } | Measure-Object | Select-Object Count
```

- `wslc compose config`：compose ファイルを読み込み、変数を展開した結果を表示するコマンド（ここでは表示を捨てて、エラーがないことだけを見る）。警告は `knowledge_fs` / `iris` / `opengauss` に関するものだけなら問題ない。いずれも標準構成では起動しないサービスである。
- `wslc compose --dry-run up -d`：実際には起動せず、実行される wslc のコマンドを表示する。2 行目はそこから Windows フォルダのマウントを数えている。**`Count` が 5** であること（override を置き忘れていると 27 になる）。5 件の内訳は、nginx、ssrf_proxy ×2、sandbox の設定、Elasticsearch の起動スクリプト。
- ベクトルストアが api に渡っているかも確認する。`wslc compose --dry-run up -d 2>&1 | Select-String -Pattern '--name dify-api-1 '` で表示される 1 行に、`-e VECTOR_STORE=elasticsearch-ja` が含まれていればよい。

> `--dry-run` は学習に便利。`wslc compose --dry-run up -d` の出力を眺めると、compose ファイルの各サービスが `wslc network create` / `wslc run` / `wslc create` などのどんなコマンドに変換されるかが分かる。

## 5. 起動

**【通常モード】** の PowerShell で実行する。**【管理者モード】で起動しないこと**（【通常モード】からコンテナーが見えなくなる）。

```powershell
cd "$env:DIFY_WSLC_HOME\dify\docker"
wslc compose up -d --wait-timeout 600
```

- `-d`：バックグラウンドで起動する（付けないと、起動後にログを表示し続ける。`Ctrl+C` で抜けてもコンテナーは止まらない）。
- `--wait-timeout 600`：依存先が準備できるまでの最大待ち時間（秒）。
- 初回はイメージ（合計数 GB）の取得に時間がかかる。進捗を見ながら先に取得したい場合は、`wslc compose pull` を先に実行してもよい。
- 起動は依存関係の順に進む。`db_postgres` が準備できてから `api` などが作られ、初回は DB のマイグレーションに数分かかる。
- Elasticsearch は、コンテナーを作ったとき（初回や、設定変更・更新で作り直したとき）に、日本語解析プラグイン（analysis-icu / analysis-kuromoji）をインターネットから取得してインストールし、それから起動する（1〜2 分かかる）。`stop` / `start` では再取得しない。様子は `wslc compose logs -f elasticsearch` で確認できる。
- 失敗したサービスがあっても、残りのサービスの起動は続く。最後に失敗したサービスの一覧が表示され、終了コード 1 で終わる。
- 実行のたびに `wslc-compose: warning: knowledge_fs ...`、`iris ...`、`opengauss ...` の警告が表示される。標準構成では起動しないサービスに関するもので、無視してよい。

## 6. 動作確認

```powershell
wslc compose ps
```

次の 15 コンテナーが実行中であること。`init_permissions` は初期化が終わると終了するので、終了コード 0 で止まっていれば正常。

`api`、`api_websocket`、`worker`、`worker_beat`、`web`、`nginx`、`db_postgres`、`redis`、`elasticsearch`、`sandbox`、`ssrf_proxy`、`plugin_daemon`、`agent_backend`、`agent_ssrf_proxy`、`local_sandbox`

（Elasticsearch のコンテナー名は、Dify の設定により `dify-elasticsearch-1` ではなく `elasticsearch` になる。）

ネットワークに固定のアドレス帯が割り当てられていることも確認する。

```powershell
wslc network inspect dify_default | Select-String '"Subnet"'
# "Subnet": "10.250.0.0/24"
```

`api` が `(healthy)` になったら、ブラウザで開く。

> **起動直後は、画面や API がしばらく応答しないことがある（検証機の実起動で確認）。**
> - `up -d` が終わった直後は、web の準備ができておらず、`http://localhost/` がタイムアウトすることがある。1〜2 分待ってから開き直す。
> - コンテナーを作り直した直後（`down` → `up -d` など）は、api が DB のマイグレーションを確認してから受け付けを始めるため、数分間 `502 Bad Gateway` になることがある。`wslc compose ps` で `dify-api-1` が `(healthy)` になるまで待つ。

```powershell
Start-Process http://localhost/
```

初回は `/install` で Dify の管理者アカウントを作成する（Dify にログインするためのアカウントで、Windows の【管理者モード】とは関係ない）。

> ポートは Windows のループバックに公開される。WSL ディストリの中から `curl localhost` しても届かないので、確認は必ず Windows 側で行う。

初回の検証では、次の項目を記録する。

- [ ] `wslc compose up -d` の終了コードと、失敗したサービスの有無
- [ ] `/install` で管理者を作成し、ログインできる
- [ ] プラグイン（例：モデルプロバイダー）をインストールできる
- [ ] モデル API を呼ぶ簡単なワークフローが動く
- [ ] コードノード（`sandbox`）が動く
- [ ] プラグインをインストールした後、`wslc compose logs ssrf_proxy` に `marketplace.dify.ai` や `pypi.org` への通信が記録されている（plugin_daemon の通信が ssrf_proxy を経由している。付録 G-5）
- [ ] Windows を再起動した後、自動で復帰する（復帰しなければ `wslc compose up -d`）

### 6-2. 日本語の形態素解析（kuromoji）とハイブリッド検索

**① kuromoji が入っていることを確認する**（【通常モード】、`dify\docker` で実行）

```powershell
wslc compose exec -T elasticsearch bin/elasticsearch-plugin list
# analysis-icu
# analysis-kuromoji
```

Elasticsearch は Windows の `localhost:9200` に公開されているので、PowerShell から形態素解析を試せる（ユーザー `elastic`、パスワード `elastic` は Dify 標準の設定）。

```powershell
$auth = @{ Authorization = 'Basic ' + [Convert]::ToBase64String([Text.Encoding]::ASCII.GetBytes('elastic:elastic')) }
$body = [Text.Encoding]::UTF8.GetBytes('{"analyzer":"kuromoji","text":"東京都で開催されたイベントに参加しました"}')
(Invoke-RestMethod -Method Post -Uri http://localhost:9200/_analyze -Headers $auth -ContentType 'application/json; charset=utf-8' -Body $body).tokens.token
# 東京 / 都 / 開催 / イベント / 参加 のように、単語に分割され、助詞などが除かれる
```

**② Dify でハイブリッド検索を使う**（ブラウザで操作）

ハイブリッド検索は、意味の近さで探すベクトル検索と、キーワードで探す全文検索（ここで kuromoji が使われる）を組み合わせる方式。Dify の画面で、ナレッジごとに設定する。

1. 先に、Dify の「設定」→「モデルプロバイダー」で、**埋め込み（Embedding）モデル** を使えるようにしておく。リランク（Rerank）モデルは任意。
2. 「ナレッジ」→「ナレッジを作成」でファイルを取り込み、「チャンク設定」の画面で次のように選ぶ（画面の表記は Dify 1.20.0 で確認した日本語表示に合わせている）。
   - **インデックス方法：「高品質」**（「経済的」を選ぶと Elasticsearch を使わないキーワード索引になり、ハイブリッド検索を選べない）
   - **検索設定：「ハイブリッド検索」**。ベクトル検索と全文検索の結果の合わせ方を、「ウェイト設定」（両者の重みを指定）か「Rerank モデル」で選ぶ。
3. 作成済みのナレッジは、ナレッジの「設定」→「検索設定」で変更できる。「検索テスト」で、日本語のクエリで結果を確かめられる。

**③ kuromoji が実際に使われていることを確認する（任意）**

ナレッジを「高品質」で作成すると、Elasticsearch にインデックスができる。その設定に `ja_analyzer`（kuromoji を使う Dify の日本語アナライザー）が含まれていればよい。

```powershell
Invoke-RestMethod -Uri 'http://localhost:9200/_cat/indices?v' -Headers $auth
(Invoke-RestMethod -Uri 'http://localhost:9200/_all/_settings' -Headers $auth | ConvertTo-Json -Depth 20) -match 'kuromoji_tokenizer'   # True ならよい
```

> **既に Weaviate でナレッジを作っていた場合：** ベクトルストアを切り替えても、既存のナレッジは自動では移行されない。新しく作り直すか、Dify の `vdb-migrate` コマンドで移行する（`wslc compose exec api flask vdb-migrate`）。

## 7. 日常の操作

**【通常モード】** の PowerShell で、compose ファイルのあるフォルダ（`dify\docker`）に移動してから実行する。

| 操作 | コマンド | データ |
| --- | --- | --- |
| 起動 / 設定の反映 | `wslc compose up -d` | — |
| 状態確認 | `wslc compose ps` | — |
| ログ | `wslc compose logs -f api`（`-n 200` で末尾のみ。`Ctrl+C` で抜ける） | — |
| コンテナー内でコマンド実行 | `wslc compose exec api bash` | — |
| 停止 / 再開 | `wslc compose stop` / `wslc compose start` | 残る |
| 再起動 | `wslc compose restart api` | 残る |
| 削除（コンテナーとネットワーク） | `wslc compose down` | 残る |
| **全削除** | `wslc compose down -v` | **確認なしで、DB・アップロードファイル・プラグインを含めて消える** |
| 実行されるコマンドの確認 | `wslc compose --dry-run up -d` | — |

`wslc compose` が作ったものは、本物の wslc のコマンドでも確認できる（`wslc compose` は、これらを組み合わせて実行している）。

```powershell
wslc list -a          # コンテナーの一覧（他のプロジェクトのものも含む）
wslc network list     # ネットワーク（dify_default など）
wslc volume list      # 名前付きボリューム（dify_dify_db_postgres など）
wslc images           # イメージ
```

- データは、wslc セッションの仮想ディスク上の名前付きボリュームに入っている。`dify\docker\volumes\` 配下には保存されない。
- `up -d` は、設定が変わったサービスだけを作り直す（変わっていないコンテナーはそのまま）。

---

付録の作業も、**特に指定がなければすべて【通常モード】** の PowerShell で行う。【管理者モード】が必要なのは、付録 E の一部だけ（表中に明記）。

## 付録 A. 設定の変更（ポートなど）

### A-1. wslc-compose 0.7.2 の制約

Dify は、`dify\docker\envs\**\*.defaults` に `KEY=${KEY-既定値}` の形で既定値を持っている。Docker Compose は、この `${KEY}` をルートの `.env` の値で展開する。一方 wslc-compose 0.7.2 は、ルートの `.env` を参照せず、**PowerShell の環境変数** だけで展開する。そのため、`.defaults` にあるキーは、`.env` に書いても既定値で上書きされる。

![.env が効かない仕組み：Docker Compose は .defaults の ${VECTOR_STORE} を .env の値で展開するが、wslc-compose 0.7.2 は展開しないため既定値になる。本手順では override の environment か PowerShell の環境変数で渡して対処する](images/env-precedence.ja-JP.svg)

キーが `.defaults` にあるかどうかは、次のコマンドで確認できる（`dify\docker` で実行）。

```powershell
Get-ChildItem .\envs -Recurse -Filter *.defaults | Select-String '^CONSOLE_API_URL='
```

- **何も表示されない場合（例：`SECRET_KEY`）：** `.env` に書けば反映される。
- **表示された場合（例：`CONSOLE_API_URL`）：** `wslc compose` を実行する PowerShell で、環境変数として設定する。

### A-2. ポートを変える

ポート 80 を 8080 に変える例。公開ポートに加えて、ポート 80 を前提にした 3 つの URL（WebSocket の `NEXT_PUBLIC_SOCKET_URL`、`TRIGGER_URL`、`ENDPOINT_URL_TEMPLATE`）も合わせる。

```powershell
$env:EXPOSE_NGINX_PORT      = '8080'
$env:NEXT_PUBLIC_SOCKET_URL = 'ws://localhost:8080'
$env:TRIGGER_URL            = 'http://localhost:8080'
$env:ENDPOINT_URL_TEMPLATE  = 'http://localhost:8080/e/{hook_id'   # 末尾の } は付けない（下記）
wslc compose up -d --force-recreate
```

- **`ENDPOINT_URL_TEMPLATE` の末尾の `}` を付けない理由：** wslc-compose 0.7.2 は、`.defaults` の `${ENDPOINT_URL_TEMPLATE-http://localhost/e/{hook_id}}` で、`${...}` の終わりを `{hook_id}` の `}` と判定してしまう。そのため、残った `}` が値の末尾に付け足される。
- 443 番は `EXPOSE_NGINX_SSL_PORT`、5003 番は `EXPOSE_PLUGIN_DEBUGGING_PORT` で変える。
- ブラウザでは `http://localhost:8080/` を開く。

### A-3. 環境変数で設定するときの注意

- **環境変数は、その PowerShell でだけ有効。** PowerShell を開き直すと消える。`wslc compose` を実行する前に毎回設定する必要があるので、設定を `.ps1` ファイルにまとめておき、`. .\my-dify-env.ps1` のように読み込むとよい（付録 F の `settings.psd1` と `dify.cmd` は、これを自動で行う）。
- **変更は自動では反映されない。** wslc-compose がコンテナーを作り直すかどうかは、env ファイルそのものの内容で判定している。環境変数で展開した後の値は判定に使われない。そのため、値を変えたら `wslc compose up -d --force-recreate` で作り直す。
- **設定し忘れると、既定値に戻ることがある。** 環境変数を設定しないまま `up -d` を実行しても、それだけではコンテナーは作り直されない。しかし、イメージの更新などで作り直しが起きた時点で、既定値に戻る。`EXPOSE_NGINX_PORT` などの公開ポートは compose ファイル本体で使われているので、設定し忘れると、その場で nginx がポート 80 で作り直される。

### A-4. アップロードの上限を変える

ファイルのアップロードの上限は、次の 2 か所で決まる。どちらかが小さいと、その値で止まる。

| 場所 | 設定 | Dify の既定 | 本手順の値 | `.env` に書けば効くか |
| --- | --- | --- | --- | --- |
| Dify（api） | `UPLOAD_FILE_SIZE_LIMIT`（MB） | 15 | 500 | 効く（`.defaults` に値がなく、api には `.env` がそのまま渡る） |
| nginx | `NGINX_CLIENT_MAX_BODY_SIZE` | 100M | 550M | wslc-compose 0.7.2 だけでは効かない。override が nginx に渡している |

- **値を変える：** `.env` の 2 行を書き換えて、`wslc compose up -d --force-recreate` を実行する。nginx の値は、`UPLOAD_FILE_SIZE_LIMIT` より少し大きくしておく。
- **既存の環境に追加する場合（この版より前の手順で作った `.env`）：** `.env` の末尾に `UPLOAD_FILE_SIZE_LIMIT=500`、`NGINX_CLIENT_MAX_BODY_SIZE=550M`、`UPLOAD_FILE_BATCH_LIMIT=20`、`LOG_TZ=Asia/Tokyo` の 4 行を追記する（4-2 で後から加えた設定）。あわせて、override を最新版にコピーし直す（4-1）。その後 `wslc compose up -d --force-recreate` を実行する（便利スクリプトの `setup.cmd` は、足りない行を自動で追記する）。
- **確認する：** 次の 2 つが、それぞれ `500` と `client_max_body_size 550M;` を表示すればよい。

  ```powershell
  cd "$env:DIFY_WSLC_HOME\dify\docker"
  wslc compose exec -T api printenv UPLOAD_FILE_SIZE_LIMIT
  wslc compose exec -T nginx grep client_max_body_size /etc/nginx/nginx.conf
  ```

- **一度にアップロードできる数：** `UPLOAD_FILE_BATCH_LIMIT`（Dify の既定 5、本手順では 20）。`.env` に書けば効く。
- **画像・動画・音声は別の上限：** `UPLOAD_IMAGE_FILE_SIZE_LIMIT`（既定 10）、`UPLOAD_VIDEO_FILE_SIZE_LIMIT`（既定 100）、`UPLOAD_AUDIO_FILE_SIZE_LIMIT`（既定 50）。いずれも `.env` に書けば効く（単位は MB）。
- **大きなファイルの取り込みには時間とメモリが要る：** アップロードできても、ナレッジへの取り込み（テキストの抽出と分割、ベクトル化）には時間がかかる。Elasticsearch のメモリ上限は 2 GiB（Dify 標準）なので、数百 MB の文書は分割してから取り込むほうが確実。

## 付録 B. バックアップ

DB のダンプを取る例。コンテナーの中でファイルに書き出してから、`wslc cp` で Windows 側にコピーする。PowerShell のパイプを経由させないので、文字コードや改行の変換が起きない。

```powershell
cd "$env:DIFY_WSLC_HOME\dify\docker"
wslc compose exec -T db_postgres pg_dump -U postgres -Fc -f /tmp/dify.dump dify
wslc cp dify-db_postgres-1:/tmp/dify.dump .\dify.dump
```

ユーザー名 `postgres` と DB 名 `dify` は既定値。

## 付録 C. Dify のバージョンアップ

`.env` と `docker-compose.override.yaml` は Dify の `.gitignore` の対象なので、タグを切り替えても上書きされない。

```powershell
cd "$env:DIFY_WSLC_HOME\dify"
git fetch --depth 1 origin tag <新しいタグ>
git checkout <新しいタグ>
cd docker
```

起動する前に次を確認する。

1. **`.env.example` の差分：** 新しい必須項目が増えていれば、`.env` に追記する。
2. **「4-3. 設定の確認」を再実行する：** マウント数が 5 のままか、api に `VECTOR_STORE` が渡っているかを確認する。増えていれば、新しいバージョンでバインドマウントが追加されている。override ファイルに、名前付きボリュームへの置き換えを追加する。
3. **override で書き換えているサービスの変更点：** `nginx`、`ssrf_proxy`、`agent_ssrf_proxy` の `volumes` / `entrypoint` と、`nginx\`、`ssrf_proxy\` 配下のファイル名が変わっていないか確認する。変わっていれば、override の `cp` 対象を合わせる。
4. 問題がなければ `wslc compose pull` → `wslc compose up -d`。設定が変わったサービスだけが作り直される。

> **Dify 1.20.0 から 1.21.0 へ更新する場合の注意点：**
> - 本リポジトリの `operations\dify-wslc\docker-compose.override.yaml` を `dify\docker\` にコピーし直すこと（1.21.0 で追加された `external-agents` プロファイル用サービス `worker_external_agents` の定義を含む）。
> - RAG パイプラインを利用中の既存環境では、Dify 公式 `docker/README.md` の案内に従い、新規パイプライン実行を止めてキュー（`pipeline` / `priority_pipeline`）が空になってからワーカーを入れ替えること。
> - 1.21.0 から Agent コントロールプレーン認証（`DIFY_AGENT_API_TOKEN`）が fail-closed（未設定や空文字で HTTP 503）になった。標準構成では `envs/core-services/dify-agent.defaults` と `api.defaults` の既定トークンが一致しているため、空で上書きしない限りそのまま起動する。独自トークンへ変更する場合は、`.defaults` にあるキーのため PowerShell の環境変数（または `settings.psd1`）で `DIFY_AGENT_API_TOKEN` を渡す（付録 A-1）。

## 付録 D. 構成の説明

構成の全体像は、冒頭の「これから作る環境」の図を参照。ここでは、その構成にするために override で何を変えているかと、その理由を説明する。

- **Dify のファイルには手を加えない。** 追加するのは `dify\docker\` 直下の `.env` と `docker-compose.override.yaml` だけ（どちらも Dify の `.gitignore` の対象）。override の原本と便利スクリプトは `operations\dify-wslc\` に置く。
- **`docker-compose.override.yaml`** は、Dify 標準で 26 件ある Windows フォルダのバインドマウントを 5 件に減らす（Elasticsearch の起動スクリプトの 1 件を含む）。
  - DB・Redis・ファイル保存領域・プラグインのデータは、名前付きボリュームに移す（データは wslc セッションの仮想ディスク内に置かれる）。Elasticsearch のデータは、Dify 標準の設定ですでに名前付きボリューム（`dify_es01_data`）になっている。DB を Windows のファイルシステム（virtiofs 経由）に置かないことで、社内端末のウイルス対策製品によるスキャンなどの影響を受けにくくする（効果は未計測）。
  - nginx と 2 つの Squid プロキシは、設定フォルダを読み取り専用で 1 回だけマウントし、起動時にファイルを元の場所へコピーする。
  - 「セッションあたり約 15 マウント」の上限への保険も兼ねる。この上限は wslc 3.0.5.0 では再現しなかった（[research/wslc-mount-limit-investigation.ja-JP.md](../research/wslc-mount-limit-investigation.ja-JP.md)）。ただし WSL のソースには上限の仕組みが残っている。
- **wslc-compose の仕組み：** compose ファイルを読み込んで、`wslc network create` / `wslc volume create` / `wslc run` などのコマンドを、依存関係の順に実行する。デーモンや状態ファイルは持たず、状態はコンテナーのラベル（`com.wslc-compose.*`）で管理する。`wslc compose --dry-run ...` で、実行されるコマンドをいつでも確認できる。
- **ベクトルストアの受け渡し：** wslc-compose 0.7.2 は、`envs\core-services\api-worker.defaults` の `VECTOR_STORE=${VECTOR_STORE-weaviate}` を、ルートの `.env` を参照せずに展開する。そのため、何もしないと api や worker の中では `weaviate` に戻ってしまう。override で api / api_websocket / worker / worker_beat など（プロファイル用の `worker_external_agents` / `worker_knowledge_fs_upgrade` を含む）に `environment: VECTOR_STORE: ${VECTOR_STORE:-weaviate}` を加えている。`environment` は compose ファイル本体の書き方なので `.env` から展開され、wslc でも env ファイルより優先される（`-e` は `--env-file` より強い。実機で確認済み）。
- **Elasticsearch の調整：** wslc の VM は、Elasticsearch が推奨する `vm.max_map_count=262144` より小さい 65530 で、wslc からは変更できない。そこで override で `node.store.allow_mmap=false` を設定し、この値に依存しない読み書き方式にしている（Elasticsearch の公式ドキュメントにある代替策）。メモリ上限（2 GiB）、シングルノード構成、認証（ユーザー `elastic`、パスワード `elastic`）は Dify 標準の設定のまま。
- **日本語解析プラグイン：** `VECTOR_STORE=elasticsearch-ja` のとき、Dify の Elasticsearch 起動スクリプトが `analysis-icu` と `analysis-kuromoji` をインストールしてから Elasticsearch を起動する。プラグインはコンテナーの中に入るので、コンテナーを作り直すたびに再取得する（合計約 16 MB）。
- 起動するサービスは、`.env.example` の既定（`weaviate,postgresql,collaboration`）のうち、`weaviate` を `elasticsearch-ja` に替えたもの。Kibana（`elasticsearch` プロファイル）は起動しない。
- **アップロードの上限：** `.env` で Dify の上限（`UPLOAD_FILE_SIZE_LIMIT=500`）を上げ、override で nginx の上限（`NGINX_CLIENT_MAX_BODY_SIZE`、既定 550M）を渡している。nginx の値は `envs\infrastructure\nginx.defaults` の `${...}` で決まり、wslc-compose 0.7.2 では `.env` から展開されないため（付録 A-4）。
- **ネットワークのアドレス帯と SSRF プロキシ：** 付録 G を参照。

## 付録 E. トラブルシューティング

| 症状 | 原因と対処 |
| --- | --- |
| `wslc compose` が「認識されないコマンド: 'compose'」になる | 本物の `wslc.exe` が先に見つかっている。【通常モード】で 2-3 のプロファイル設定を行い、【通常モード】で開き直す。プロファイルが読み込まれない場合は、実行ポリシーを確認する（2-2）。【管理者モード】の PowerShell では、2-2・2-3 の設定が効かないことがある。または `wslc-compose` と書く |
| `uv tool install` で `Executables already exist: wslc-compose.exe, wslc.exe` | pipx などで wslc-compose を入れている。バージョンが 0.7.2 ならそのまま使う（2-1） |
| 起動直後に `http://localhost/` がタイムアウトする、または API が `502 Bad Gateway` | web や api がまだ起動中。`wslc compose ps` で `dify-api-1` が `(healthy)` になるまで待ってから開き直す（6 章） |
| `wslc-compose` が見つからない | 2-1 の後で PowerShell を開き直していない。または `%USERPROFILE%\.local\bin` が PATH にない。【通常モード】で `uv tool update-shell` を実行し、【通常モード】で開き直す |
| PowerShell の起動時や `.ps1` の実行時に「スクリプトの実行が無効になっている」「デジタル署名されていない」と表示される | 前者は実行ポリシーが `Restricted`。2-2 で RemoteSigned にする。後者はファイルにダウンロードの印が付いている。内容を確認してから `Unblock-File` で解除する |
| `wslc-compose: no compose file found (...)` と表示される | `dify\docker` 以外のフォルダで実行している。`cd "$env:DIFY_WSLC_HOME\dify\docker"` |
| コンテナーやイメージが「消えた」 | 【管理者モード】と【通常モード】の PowerShell を取り違えている。ウィンドウのタイトルに「管理者:」があれば【管理者モード】。その PowerShell を閉じて、【通常モード】で操作する |
| `port is already allocated` | 他のプロセスか、もう一方のモード（【管理者モード】側）のコンテナーがポートを使っている。【通常モード】で `wslc list -a` を実行し、何も見つからなければ【管理者モード】の PowerShell で `wslc list -a` を確認して、そのコンテナーを止める（`wslc stop <名前>`）。または付録 A でポートを変える |
| `Skipping api` と表示され、`api` が起動しない | 依存先が失敗している。`wslc compose logs init_permissions db_postgres` で原因を確認する |
| `.env` に書いた設定が反映されない、または既定値に戻った | 付録 A の制約による。環境変数で設定し、`wslc compose up -d --force-recreate` |
| `elasticsearch` が起動と停止を繰り返す。ログに `Failed to install the Japanese language analyzer plugin` | プラグインを artifacts.elastic.co から取得できていない。社内プロキシの環境では、プラグインのインストールコマンドにプロキシを設定する必要がある（例：override の `elasticsearch:` の `environment:` に `CLI_JAVA_OPTS: "-Dhttps.proxyHost=proxy.example.co.jp -Dhttps.proxyPort=8080"` を追加し、`wslc compose up -d`。Elasticsearch 8 のプラグインのインストールコマンドは `CLI_JAVA_OPTS` を読む。未検証） |
| ナレッジの作成やファイルの取り込みが失敗し、api や worker のログに Elasticsearch への接続エラーが出る | Elasticsearch の起動が終わっていない（プラグインのインストール中）。`wslc compose ps` で `elasticsearch` が実行中になってから再試行する。`.env` の `COMPOSE_PROFILES` に `elasticsearch-ja` があるかも確認する |
| 15 MB（または 100 MB）を超えるファイルをアップロードできない。「ファイルが大きすぎる」と表示される、または `413 Request Entity Too Large` になる | 15 MB で止まる場合は、`.env` に `UPLOAD_FILE_SIZE_LIMIT` がない。100 MB 前後で `413` になる場合は、nginx の上限が既定のまま（override が古い）。付録 A-4 のとおり `.env` と override を直し、`wslc compose up -d --force-recreate` |
| ナレッジの検索設定で「ハイブリッド検索」を選べない | インデックス方法が「経済的」になっている。「高品質」にする（埋め込みモデルが必要） |
| `network 'dify_default' conflicts with the requested settings: ipam.subnet` と表示されて止まる | サブネットを固定する前に作られたネットワークが残っている。`wslc compose down`（`-v` は付けない）の後に `wslc compose up -d`（付録 G-3） |
| VPN（Cisco Secure Client など）に接続すると、Dify の画面が開けない、またはコンテナーから社内のサーバーに届かない | 社内のアドレス帯と、Dify のネットワークのアドレス帯が重なっている可能性がある。付録 G-1 の手順で確認する |
| HTTP リクエストノードなどから社内の API を呼ぶと、拒否される（403 など） | SSRF プロキシが、プライベートアドレス宛ての通信を拒否している。`.env` に許可する宛先を書く（付録 G-4） |
| プラグインのインストールが失敗する（ダウンロードや依存パッケージのインストールでエラー） | plugin_daemon の通信は ssrf_proxy を経由する（付録 G-5）。`wslc compose ps` で ssrf_proxy が実行中か確認し、`wslc compose logs ssrf_proxy` で拒否（`TCP_DENIED`）が出ていないか確認する。社内の PyPI ミラーなどを使う場合は、許可リストに追加する |
| 社内の LLM などを使うプラグイン（モデルプロバイダー）が接続できない | 同上。plugin_daemon の通信も SSRF 対策の対象になる。宛先を `SSRF_PROXY_ALLOW_PRIVATE_IPS` / `_DOMAINS` に追加する。HTTPS で 443 番以外のポートを使う宛先は通らない（付録 G-5）。社内プロキシを経由しないと届かない環境では、多段プロキシを設定する（付録 G-6） |
| Cisco SSE 環境で、イントラ内の Azure OpenAI / Microsoft Foundry に接続できない | 社内プロキシを経由する多段プロキシの設定が必要（付録 G-6）。設定済みなら、`wslc compose logs ssrf_proxy` で、`[override] upstream proxy` の表示、`Connection to corp_upstream failed`（社内プロキシに接続できない）、`TCP_DENIED`（許可リストが足りない）を確認する |
| `Too many volumes have been mounted (limit: 15)` / `0x8007000e` | セッションのマウント枠を使い切っている（3.0.5.0 では未再現）。【通常モード】で `wsl --shutdown` を実行した後、`wslc compose up -d`。**`wsl --shutdown` は WSL のディストリとコンテナーをすべて止める** |
| wslc のコマンドがすべて応答しない | セッションのデッドロック。**【管理者モード】** の PowerShell を開いて `Restart-Service WslService -Force` を実行し（WSL 全体が再起動する）、終わったらその PowerShell を閉じる。Dify の操作は【通常モード】に戻って行う |

## 付録 F. 便利スクリプト（setup.cmd / dify.cmd）

4 章の手作業と、`wslc compose` の操作・付録 A の環境変数の設定を自動化するスクリプトを `operations\dify-wslc\` に用意している。仕組みを理解した後の日常の運用や、多人数のハンズオンでの配布に使う。

### F-1. ファイル

| ファイル | 役割 |
| --- | --- |
| `setup.cmd` / `setup.ps1` | 初期セットアップ（4 章の自動化）。前提ソフトウェアの確認、override のコピー、`.env` の作成、ポートの空きの確認、4-3 の設定の確認。何度実行してもよい（既存の `.env` は保持し、後から手順書に加えた設定の行が足りなければ追記する） |
| `dify.cmd` / `dify.ps1` | `wslc compose` の操作。`dify\docker` に移動し、`settings.psd1` の設定を環境変数にしてから、wslc-compose を呼び出す |
| `settings.psd1` | ポートなどの設定（付録 A を自動化）。すべてコメントアウトのままなら既定値 |
| `common.ps1` | 共通処理 |

`.cmd` は、`powershell.exe -NoProfile -ExecutionPolicy Bypass -File ...` で `.ps1` を呼び出す。そのため、実行ポリシーを変えていない端末でも動く。RemoteSigned の端末では、`.\setup.ps1` / `.\dify.ps1` を直接実行してもよい。

### F-2. 使い方

**【通常モード】** の PowerShell で実行する（`.cmd` は、ダブルクリックではなく PowerShell から実行する）。

```powershell
cd "$env:DIFY_WSLC_HOME\operations\dify-wslc"
.\setup.cmd           # 初回（4 章の代わり）
.\dify.cmd up         # 起動
.\dify.cmd open       # ブラウザで開く
.\dify.cmd help       # 使い方
```

| `dify.cmd` | 同じ操作の `wslc compose`（`dify\docker` で実行） |
| --- | --- |
| `.\dify.cmd up` | `wslc compose up -d --wait-timeout 600`（`settings.psd1` が変わっていれば、さらに `--force-recreate`） |
| `.\dify.cmd ps` / `logs -f api` / `stop` / `start` / `down` | `wslc compose ps` / `logs -f api` / `stop` / `start` / `down` |
| `.\dify.cmd down -v` | `wslc compose down -v`（`dify.cmd` は、`DELETE` と入力して確定するまで実行しない） |
| `.\dify.cmd open` | `Start-Process http://localhost/` |
| `.\dify.cmd --dry-run up` | `wslc compose --dry-run up -d` |
| `.\dify.cmd exec -T db_postgres psql -U postgres` など | 上記以外は、そのまま wslc-compose に渡す |

### F-3. settings.psd1 による設定

付録 A の環境変数を、ファイルで管理できる。変更したら `.\dify.cmd up` を実行する。前回の設定との違いを検知して、自動で `--force-recreate` を付ける。

```powershell
@{
    HttpPort        = 8080     # 公開ポートと、関連する 3 つの URL をまとめて変更（} の不具合にも対処）
    # HttpsPort       = 8443
    # PluginDebugPort = 15003
    Env = @{
        # CONSOLE_API_URL = 'http://dify.example.local'
    }
}
```

`wslc compose` を直接使うときに `settings.psd1` の設定を環境変数に適用するには、`dify\docker` で次を実行する。

```powershell
& { . ..\..\operations\dify-wslc\common.ps1; Set-DifyEnvironment (Get-DifyEnvironment (Get-DifySettings)) }
```

## 付録 G. 社内ネットワーク（Cisco Secure Client など）との経路の衝突と、社内リソースへのアクセス

### 背景

Windows に Cisco SSE（Cisco Secure Client）などの VPN クライアントを導入していて、社内で RFC 1918 のプライベートアドレス `172.16.0.0/12` を使っている企業では、VPN クライアントがこの帯域を「社内ネットワーク宛て」としてルーティングすることがある。

一方、wslc（Docker と同じエンジン）は、コンテナー用ネットワークのサブネットを、既定で `172.17〜172.31.x.x` から自動で割り当てる（検証機では 172.17 / 172.18 / 172.19 / 172.20 が使われた）。両者が重なると、次のような問題が起きることがある。

- Windows とコンテナーの間の通信が不安定になる
- コンテナーから、社内の同じ帯域にあるホスト（DB、LLM の API など）に届かない

本手順の override ファイル（`docker-compose.override.yaml`）は、Dify が作るすべてのネットワークに、社内と重なりにくいアドレス帯を固定で割り当てて、この衝突を避けている。

| ネットワーク | 用途 | サブネット |
| --- | --- | --- |
| `dify_default` | ほぼ全サービス（api / worker / web / db / redis / nginx / elasticsearch など） | `10.250.0.0/24` |
| `dify_ssrf_proxy_network` | sandbox / api / ssrf_proxy 間（外部接続なし） | `10.250.1.0/24` |
| `dify_local_sandbox_proxy_network` | agent_ssrf_proxy と local_sandbox 間（外部接続なし） | `10.250.2.0/24` |
| `dify_agent_sandbox_network` | agent_backend から local_sandbox への制御用（外部接続なし） | `10.250.3.0/24` |
| `dify_milvus` / `dify_opensearch-net` | Milvus / OpenSearch を使う場合だけ作られる | `10.250.4.0/24` / `10.250.5.0/24` |

### G-1. 社内のアドレス帯と重なっていないか確認する

**【通常モード】** の PowerShell で、**VPN に接続した状態で** 実行する。

```powershell
# VPN クライアントが追加した経路（10.250.x.x が含まれていないか確認する）
Get-NetRoute -AddressFamily IPv4 | Where-Object { $_.DestinationPrefix -like '10.*' -or $_.DestinationPrefix -like '172.*' } |
    Sort-Object DestinationPrefix | Format-Table DestinationPrefix, NextHop, InterfaceAlias -AutoSize
```

- `10.250.` で始まる宛先や、`10.0.0.0/8` のように `10.250.0.0/16` を含む広い宛先が、VPN のインターフェース（`Cisco AnyConnect` / `Cisco Secure Client` など）に向いている場合は、重なっている可能性がある。ネットワーク管理者に、社内で使っていない帯域を確認する。
- 社内のアドレス帯は、ネットワーク管理者に確認するのが確実（VPN の設定によっては、経路表に出ないこともある）。

### G-2. サブネットを変更する

`dify\docker\docker-compose.override.yaml` の末尾の `networks:` セクションで、`subnet` と `gateway` を書き換える。

```yaml
  default:
    ipam:
      driver: default
      config:
        - subnet: 10.250.0.0/24     # ← 空いている帯域に変える
          gateway: 10.250.0.1       # ← そのサブネットの先頭のアドレス
```

- **選べる範囲：** `10.0.0.0/8`、`172.16.0.0/12`、`192.168.0.0/16` の中から選ぶ。Dify の SSRF プロキシ（Squid）は、この範囲から来た通信だけを受け付けるため、それ以外の帯域にすると、Dify から外部への通信が拒否される。
- 6 つのネットワークが、互いに重ならないようにする。
- wslc では、1 つのネットワークに IPv4 のサブネットを 1 つだけ指定できる（IPv6 は不可）。
- 変更は、`operations\dify-wslc\docker-compose.override.yaml`（原本）にも反映しておく。

### G-3. 変更を反映する

すでに起動したことがある場合、既存のネットワークのサブネットは変えられない。一度 `down` してから `up` し直す。`down` では、名前付きボリュームのデータは消えない（**`-v` は付けない**）。

```powershell
cd "$env:DIFY_WSLC_HOME\dify\docker"
wslc compose down
wslc compose up -d --wait-timeout 600
wslc network inspect dify_default | Select-String '"Subnet"'     # 新しいサブネットになっていること
```

`down` せずに `up` すると、`wslc-compose: network 'dify_default' conflicts with the requested settings: ipam.subnet; ...` と表示されて止まる（安全のため、既存のネットワークは自動では作り直されない）。

### G-4. Dify から社内の API などを呼ぶ（SSRF プロキシの許可リスト）

経路の衝突を直しても、**Dify の SSRF プロキシ（ssrf_proxy）は、既定でプライベートアドレス宛ての通信をすべて拒否する**（`10.0.0.0/8`、`172.16.0.0/12`、`192.168.0.0/16`、`100.64.0.0/10` など）。これは、ワークフローから社内のサーバーを不正に呼び出されないための、セキュリティ上の制御である。

ワークフローの HTTP リクエストノード、ツール、プラグインから社内の API を呼ぶ場合は、`dify\docker\.env` の末尾に、許可する宛先をカンマ区切りで追記する。

```text
SSRF_PROXY_ALLOW_PRIVATE_IPS=172.20.10.0/24,10.1.2.3
SSRF_PROXY_ALLOW_PRIVATE_DOMAINS=internal-llm.example.co.jp
```

- `SSRF_PROXY_ALLOW_PRIVATE_IPS`：許可する IP アドレスまたはアドレス帯（CIDR）。
- `SSRF_PROXY_ALLOW_PRIVATE_DOMAINS`：許可するドメイン（その配下も含む）。
- 許可する宛先は、必要なものだけに絞ること。
- 書いたら `wslc compose up -d` で反映する（ssrf_proxy と agent_ssrf_proxy が作り直される）。

> 本来この 2 つは、`dify\docker\.env` に書けば Docker Compose が反映する設定である。wslc-compose 0.7.2 では反映されない（付録 A-1 の制約）ため、override で `.env` の値を ssrf_proxy と agent_ssrf_proxy に明示的に渡している。

### G-5. plugin_daemon の外部通信を ssrf_proxy 経由にする

**事実関係（Dify 1.20.0 / dify-plugin-daemon 0.6.15 のソースで確認。Dify 1.21.0 では 0.6.17-local）**

- api や worker は、外部への HTTP 通信を `SSRF_PROXY_HTTP_URL` / `SSRF_PROXY_HTTPS_URL`（= ssrf_proxy）経由で行う。
- 一方 **plugin_daemon は、この設定を読まない**。plugin_daemon には `api-worker.defaults` 経由で同じ値が渡っているが、plugin_daemon のコードはこの値を一切参照しない。plugin_daemon が使うのは、標準の `HTTP_PROXY` / `HTTPS_PROXY` / `NO_PROXY` だけである。
- Dify 標準の構成では、この 3 つが設定されていない。plugin_daemon は外部につながる `default` ネットワークにもいるため、次の通信が **ssrf_proxy を通らずに、直接インターネットや社内ネットワークに出ていく**。
  - マーケットプレイスからのプラグインのダウンロード
  - プラグインの依存パッケージのインストール（`uv pip install`。PyPI など）
  - プラグインのプロセスが行う HTTP 通信（モデルプロバイダーの API の呼び出しなど）

**本手順での対策（override で設定済み）**（通信の経路は G-6 の図を参照）

plugin_daemon に `HTTP_PROXY` / `HTTPS_PROXY` = `http://ssrf_proxy:3128` を設定し、上の通信を ssrf_proxy 経由にしている。plugin_daemon は、この 3 つの値を、プラグインのプロセスと `uv` にも引き継ぐ。

- プラグインからの通信にも、SSRF 対策（プライベートアドレス宛ての拒否）と、G-4 の許可リストが適用される。
- 通信の記録が ssrf_proxy（Squid）のログに残る。確認するには、プラグインをインストールした後に `wslc compose logs ssrf_proxy` を実行する。`marketplace.dify.ai` や `pypi.org` への `CONNECT` が記録されていればよい。
- `NO_PROXY` は `localhost,127.0.0.1,api,plugin_daemon,10.250.0.0/24,10.250.1.0/24`。
  - `api`（Dify 本体）を除外しているのは、プラグインが Dify からファイルを取得する場合などに、Squid に拒否されないようにするため。
  - `10.250.0.0/24` と `10.250.1.0/24` は、plugin_daemon が属するネットワーク。plugin_daemon がクラスターのノード同士で行う生存確認（`http://<ノードの IP>:5002/health/check`）が、Squid に送られて拒否されないようにするため（実起動で、plugin_daemon を作り直した直後に `TCP_DENIED` を確認し、この設定で解消した）。付録 G-2 でサブネットを変えた場合は、override のこの値も合わせて変える。
- ssrf_proxy が先に起動するよう、plugin_daemon の起動順も調整している。
- **PyPI ミラーの自動選択を無効にしている（`PIP_MIRROR_AUTO_DETECT=false`）。** plugin_daemon（0.6.15 のソースで確認）は既定で、起動のたびに中国の PyPI ミラー（`mirrors.aliyun.com`、`pypi.tuna.tsinghua.edu.cn`）に試しに接続する。公式の pypi.org より速ければ、プラグインの依存パッケージをそのミラーから取得する。Dify の設定ファイルにはこの項目がなく、検証機の実起動でも両ミラーへの接続が ssrf_proxy のログに記録された。依存パッケージの取得元を公式の pypi.org に固定するため、override で無効にしている。
  - 社内の PyPI ミラーを使う場合は、`dify\docker\.env` に `PIP_MIRROR_URL=<ミラーの URL>` を書く（override が plugin_daemon に渡す）。ミラーが社内にある場合は、G-4 の許可リストにも追加する。
  - 自動選択を有効に戻す場合は、`.env` に `PIP_MIRROR_AUTO_DETECT=true` を書く。

**この対策によって変わること（注意点）**

- **社内のサーバーを使うプラグインは、許可リストへの追加が必要になる。** 社内の LLM（社内の Ollama や OpenAI 互換の API など）や、社内の PyPI ミラー（`PIP_MIRROR_URL`）を使う場合、そのままでは拒否される。G-4 の `SSRF_PROXY_ALLOW_PRIVATE_IPS` / `SSRF_PROXY_ALLOW_PRIVATE_DOMAINS` に宛先を追加する。
- **HTTPS は 443 番ポート宛てだけが通る**（Squid の設定）。`https://llm.example.co.jp:8443` のような宛先は拒否される。
- **環境変数のプロキシ設定に従わないプラグイン**（独自のソケット通信など）は、引き続き直接通信できる。完全に遮断するには、plugin_daemon を `default` ネットワークから外す必要がある。ただし、DB / Redis / agent_backend との接続や、リモートデバッグ用ポート（5003）の公開に影響するため、本手順では行っていない。
- **社内のプロキシを経由しないとインターネットやイントラ内に出られない環境：** ssrf_proxy の上位に社内プロキシを設定する（G-6）。
- **元に戻す（Dify 標準の直接通信にする）：** `dify\docker\.env` に次の 2 行を追記して、`wslc compose up -d` を実行する。

  ```text
  PLUGIN_DAEMON_HTTP_PROXY=
  PLUGIN_DAEMON_HTTPS_PROXY=
  ```

### G-6. 多段プロキシ：ssrf_proxy の上位に社内のプロキシを置く（Cisco SSE 環境など）

> **検証状況：** Cisco SSE の実環境では **未検証**（個人の検証機には Cisco SSE がないため）。社内に持ち込んで確認し、本節を修正する計画。検証機では、社内プロキシ役の Squid を別に立てて、仕組み（ssrf_proxy → 社内プロキシ役 → インターネット / イントラ役のサーバー）が動くことを確認した（[検証結果](Dify-1.20.0-wslc-compose-verification-report.ja-JP.md)）。

**なぜ必要か**

Cisco SSE（Cisco Secure Client）を導入した社内環境では、社内のプロキシを経由しないと、次の宛先に到達できないことがある。

- イントラ内のエンドポイント：プライベートエンドポイントで公開した Azure OpenAI / Microsoft Foundry など
- インターネット

Dify の外部通信は、ssrf_proxy（Squid）から直接出ていく。そのため、ssrf_proxy の上位に社内プロキシを置く **多段プロキシ** にする必要がある。

![外部への通信の経路：api / worker、plugin_daemon、Agent のサンドボックスの通信は ssrf_proxy を通る。ssrf_proxy はプライベートアドレス宛てを許可リスト以外拒否し、Dify 内部宛ては直接、それ以外は設定時に社内プロキシへ転送する。社内プロキシからインターネットやイントラの Azure OpenAI / Microsoft Foundry に到達する](images/egress-proxy.ja-JP.svg)

モデルプロバイダー（Azure OpenAI など）は、Dify ではプラグインとして動く。プラグインの通信が ssrf_proxy を通るのは、G-5 の plugin_daemon の設定があるためである。G-5 の設定がないと、プラグインの通信は社内プロキシを通らない。

**設定方法**

`dify\docker\.env` の末尾に、社内プロキシの情報を追記する。社内プロキシのホスト名・ポート・認証の有無は、ネットワーク管理者に確認する（PAC ファイルや、Windows の「プロキシ設定」で確認できることもある）。

```text
# 社内プロキシ（多段プロキシの上位）
SSRF_UPSTREAM_PROXY_HOST=proxy.example.co.jp
SSRF_UPSTREAM_PROXY_PORT=8080
# Basic 認証が必要な場合だけ
# SSRF_UPSTREAM_PROXY_LOGIN=user:password

# 宛先がプライベートアドレスに解決される場合は、許可リストにも追加する（G-4）
SSRF_PROXY_ALLOW_PRIVATE_DOMAINS=.openai.azure.com,.services.ai.azure.com,.cognitiveservices.azure.com
```

追記したら反映する（ssrf_proxy と agent_ssrf_proxy が作り直される）。

```powershell
cd "$env:DIFY_WSLC_HOME\dify\docker"
wslc compose up -d
wslc compose logs ssrf_proxy | Select-String 'override'     # [override] upstream proxy: proxy.example.co.jp:8080 と出ればよい
```

**仕組み（override の ssrf_proxy / agent_ssrf_proxy）**

`SSRF_UPSTREAM_PROXY_HOST` が設定されていると、起動時に Squid の設定の末尾に次の行を追加する（Dify のファイルは変更しない）。

```text
acl dify_internal dstdomain localhost api agent_backend sandbox plugin_daemon
cache_peer <社内プロキシ> parent <ポート> 0 no-query no-digest default name=corp_upstream [login=...]
always_direct allow dify_internal
never_direct allow all
```

- `never_direct allow all`：すべての通信を社内プロキシに送る（直接は出ていかない）。
- `always_direct allow dify_internal`：Dify 自身のサービス（api、agent_backend など）宛てだけは、社内プロキシに送らず直接通信する。たとえば、Agent のサンドボックスが api からファイルを取得する通信は、直接届く必要がある。
- SSRF 対策（プライベートアドレス宛ての拒否と許可リスト）は、社内プロキシに送る **前に** ssrf_proxy で行われる。

**宛先の名前解決と許可リストの関係**（検証機で確認）

| 宛先の状況 | 結果 | 必要な設定 |
| --- | --- | --- |
| コンテナーの中から名前解決できない（社内の DNS でしか引けない） | ssrf_proxy は宛先を判定できないので通し、社内プロキシが名前解決して接続する | 不要 |
| コンテナーの中から名前解決でき、プライベートアドレス（プライベートエンドポイントなど）になる | ssrf_proxy が SSRF 対策で拒否する（403） | `SSRF_PROXY_ALLOW_PRIVATE_DOMAINS` / `_IPS` に追加する |
| パブリックアドレスになる | 通る | 不要 |

Cisco SSE の環境では、コンテナーの名前解決が Windows を経由して社内の DNS に届き、プライベートエンドポイントがプライベートアドレスに解決されることがある。その場合は許可リストが必要になるので、上の設定例では最初から追加している。必要なドメインだけに絞ること。

**制約と注意点**

- **認証：** Squid が社内プロキシに渡せる認証は、Basic 認証（`login=`）だけ。NTLM / Kerberos（Windows 統合認証）を必要とするプロキシには、この方法では接続できない。その場合は、ネットワーク管理者に、Dify の PC からの接続を認証なしで許可してもらえるか相談する。
- **社内プロキシのホスト名：** コンテナーの中から名前解決できる必要がある。できない場合は IP アドレスで指定する。
- **起動直後：** ssrf_proxy の起動時に社内プロキシに接続できないと、ログに `ERROR: Connection to corp_upstream failed` が出て、しばらく社内プロキシを使えない状態になる（検証機では、数秒後に自動で回復した）。続く場合は、社内プロキシのホスト名・ポート・VPN の接続状態を確認する。
- **TLS の検査：** 社内プロキシや Cisco SSE が TLS を復号して検査する場合、各コンテナー（api、plugin_daemon など）が社内のルート CA 証明書を信頼する必要がある。本手順の範囲外（社内での検証項目）。
- **HTTPS のポート：** ssrf_proxy は、HTTPS を 443 番ポート宛てだけ通す（G-5 の注意点と同じ）。
- **この設定の対象外：** イメージの取得（`wslc compose pull`）と、Elasticsearch のプラグインの取得は、ssrf_proxy を通らない。社内プロキシが必要な場合は、それぞれ別に設定する必要がある（社内での検証項目）。
- **元に戻す：** `.env` から `SSRF_UPSTREAM_PROXY_HOST` を消して（または空にして）、`wslc compose up -d` を実行する。

**社内で検証する項目**（結果をもとに、本節を修正する）

- [ ] 社内プロキシのホスト名・ポート・認証方式（Basic / NTLM / Kerberos / 認証なし）
- [ ] `wslc compose logs ssrf_proxy` に `[override] upstream proxy: ...` が出て、`Connection to corp_upstream failed` が続かない
- [ ] コンテナーの中から、Azure OpenAI / Microsoft Foundry のエンドポイント名を名前解決したときの結果（プライベートアドレスか、解決できないか）
- [ ] Dify の「設定」→「モデルプロバイダー」で、Azure OpenAI（イントラのエンドポイント）を登録でき、チャットが動く
- [ ] ssrf_proxy のログ（`wslc compose logs ssrf_proxy`）で、該当の通信が `FIRSTUP_PARENT`（社内プロキシ経由）になっている
- [ ] TLS の検査の有無と、ルート CA 証明書が必要かどうか（`SSL certificate verify failed` などのエラーが出ないか）
- [ ] イメージの取得と、Elasticsearch のプラグインの取得に、社内プロキシの設定が必要かどうか

### G-7. この設定の範囲外のもの

- **ホスト全体の自動割り当ての帯域：** Docker の `daemon.json` の `default-address-pools` / `bip` に相当する設定は、wslc には用意されていない。wslc の既定のネットワーク（`bridge` = `172.17.0.0/16`）や、Dify 以外のプロジェクトのネットワークは、この設定では変わらない。Dify 以外のコンテナーでも衝突が起きる場合は、それぞれの compose ファイルで同じように `ipam` を指定する。
- **WSL ディストリビューション用の NAT：** Windows 側の「vEthernet (WSL ...)」アダプター（検証機では `172.21.160.0/20`）は、WSL ディストリ用のもので、この設定とは別。本手順は WSL ディストリを使わないので影響しない。同じ PC で WSL ディストリも使っていて衝突する場合は、`.wslconfig` の `networkingMode=mirrored` などを検討する。
- **wslc のセッション VM 自体：** 検証機では、wslc のセッション VM の外向きのアドレスは Windows と同じネットワーク（`192.168.1.x`）で、`172.16.0.0/12` は使われていなかった。

## 参考

- wslc-compose：https://github.com/bacarndiaye/wslc-compose （v0.7.2、PyPI: https://pypi.org/project/wslc-compose/0.7.2 ）
- uv：https://docs.astral.sh/uv/
- Dify 1.21.0 docker：https://github.com/langgenius/dify/tree/1.21.0/docker
- WSL の上限メッセージ（`MessageWslcTooManyVirtioFsShares`、2026-12-04 時点の master にも残存）：https://github.com/microsoft/WSL/blob/master/localization/strings/en-US/Resources.resw
