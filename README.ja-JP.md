![Dify 1.21.0 × wslc compose](operations/images/dify-wslc-header.ja-JP.svg)

# dify-on-wslc

[English](README.md) | **日本語**

[Dify](https://github.com/langgenius/dify) 1.21.0 を、Windows 11 の **WSL コンテナー（`wslc`）** と [wslc-compose](https://github.com/bacarndiaye/wslc-compose) で起動するためのプロジェクトです。Docker Desktop や Ubuntu などのディストリビューションを導入する必要はありません。

このリポジトリには、次のものが入っています。

- 導入の手順書
- Dify を wslc と社内ネットワークに合わせるための `docker-compose.override.yaml`
- 便利スクリプト
- 調査と検証の記録

Dify のファイルには一切手を加えないので、Dify の更新は `git checkout <タグ>` で行えます。

> **検証状況（2026-12-19）：** 個人の Windows 11 PC（WSL / wslc 3.0.5.0）において、Dify 1.20.0（wslc-compose 0.7.1）で 15 個のコンテナーがすべて起動し、初期設定、プラグイン（OpenRouter）、日本語ナレッジ（Elasticsearch + kuromoji）、チャット、ハイブリッド検索が動作することを確認済みです（[実行結果](operations/Dify-1.20.0-wslc-compose-execution-report.ja-JP.md)）。Dify 1.21.0 についても `docker/` の差分確認、override の更新、wslc-compose 0.7.2 での `config` / `--dry-run up -d` の検証（マウント 5 件・コンテナー 16 個・`VECTOR_STORE=elasticsearch-ja`）、および実起動の検証まで完了しています。**Cisco Secure Access / Secure Client を使う会社 PC では未検証です。**

## これから作る環境

![構成図](operations/images/architecture.ja-JP.svg)

- **Dify の動かし方：** Dify は wslc のセッション VM の中で動きます。PowerShell から `wslc compose`（`docker compose` に相当）で操作し、ブラウザで `http://localhost/` を開いて使います。
- **日本語の全文検索：** ベクトルストアに `elasticsearch-ja`（kuromoji のアナライザー）を使うので、日本語でハイブリッド検索ができます。
- **データの置き場所：** データは VM の仮想ディスク上の名前付きボリュームに保存します。Windows のフォルダと共有するのは、設定ファイルの 5 件だけです（Dify 標準の構成では 26 件）。
- **社内ネットワーク向けの対策（override に入っています）：**
  - VPN クライアントが `172.16.0.0/12` を社内宛てにルーティングする環境で経路が衝突しないよう、コンテナーのネットワークのアドレス帯を `10.250.0.0/24`〜に固定する
  - plugin_daemon の通信を、Dify の SSRF プロキシ経由にする（Dify 標準では SSRF プロキシを通らずに直接通信する）
  - PyPI ミラーの自動選択を無効にする（plugin_daemon は既定で、起動のたびに中国のミラーに試しに接続する）
  - SSRF プロキシの上位に社内プロキシを置く多段プロキシ（任意）。イントラ内の Azure OpenAI / Microsoft Foundry などに接続するため

## 必要なもの

| ソフトウェア | バージョン | 補足 |
| --- | --- | --- |
| Windows 11 | — | |
| WSL（`wslc.exe` を含む） | **3.0.5 以上** | `wsl --update` |
| git | 2.x | |
| uv | 0.11 以上 | `winget install --id astral-sh.uv -e`。wslc-compose 0.7.2 と、その実行に必要な Python を自動で導入する |

空きディスク 20 GB 以上（イメージが約 9 GB）、メモリ 8 GiB 以上を目安にしてください。ポート 80 / 443 / 5003 / 9200 も空けておく必要があります。初めて導入する場合の所要時間は **約 1 時間 30 分** です（うち約 25 分はイメージの取得待ち）。

## はじめかた

手順書 **[operations/Dify-wslc-compose-setup-guide.ja-JP.md](operations/Dify-wslc-compose-setup-guide.ja-JP.md)** に従って進めます。おおまかな流れは次のとおりです。

1. このフォルダを `$env:DIFY_WSLC_HOME` として登録する
2. uv と wslc-compose 0.7.2 を導入する。続いて、実行ポリシーを RemoteSigned にし、`wslc compose` が使えるよう PATH を設定する
3. Dify 1.21.0 を `dify\` に取得する
4. override を `dify\docker\` にコピーし、`.env` を作成する
5. `dify\docker\` で `wslc compose up -d` を実行し、`http://localhost/install` を開く

作業は、最初から最後まで **【通常モード】（管理者ではない）の PowerShell** で行ってください。【管理者モード】と【通常モード】では、別々の wslc セッションに接続されるためです。

手順書は、自律型 AI エージェント（コーディングエージェント）でも実行できるように書いてあります。手順書の「自律型 AI エージェントによる自動実行」の章を参照してください。

`operations\dify-wslc\` にある便利スクリプト（`setup.cmd`、`dify.cmd`）を使うと、手順 4 と日常の操作を自動化できます。ポートなどの設定は `settings.psd1` で管理できます。

### 起動と停止（導入した後）

**【通常モード】** の PowerShell で、`dify\docker` フォルダに移動してから実行します。

```powershell
cd "$env:DIFY_WSLC_HOME\dify\docker"

# 起動する（起動したら、ブラウザで http://localhost/ を開く）
wslc-compose up -d

# 停止する（コンテナーとネットワークを削除する。データは残る）
wslc-compose down
```

- **`wslc compose` でも同じです：** 手順書の手順 2 で PATH を設定していれば、`wslc compose up -d` / `wslc compose down` でも同じ操作になります。`wslc-compose` は、PATH の設定をしなくても使えます。
- **起動直後は少し待ちます：** `up -d` の後は、`wslc-compose ps` で `dify-api-1` が `(healthy)` になるまで待ってください。1〜2 分ほどは、画面がタイムアウトしたり、API が `502 Bad Gateway` を返したりすることがあります。
- **データは `down` では消えません：** DB、アップロードしたファイル、プラグイン、Elasticsearch のデータは名前付きボリュームに保存されているので、`down` しても残ります。**`wslc-compose down -v` は、データをすべて削除します。** 取り消せないので注意してください。
- **その他のよく使うコマンド：**
  - `wslc-compose ps`：状態の確認
  - `wslc-compose logs -n 200 api`：ログの表示
  - `wslc-compose stop` / `wslc-compose start`：コンテナーを残したまま、一時停止と再開

## フォルダ構成

```text
dify-on-wslc/
├─ operations/
│  ├─ Dify-wslc-compose-setup-guide.ja-JP.md                 手順書（本体）
│  ├─ Dify-1.20.0-wslc-compose-verification-report.ja-JP.md  ドライランでの検証結果（1.20.0）
│  ├─ Dify-1.20.0-wslc-compose-execution-report.ja-JP.md     実際に起動したときの実行結果（1.20.0）
│  ├─ dify-wslc/
│  │  ├─ docker-compose.override.yaml                      override の原本（dify/docker/ にコピーして使う）
│  │  ├─ setup.cmd / setup.ps1                             初期セットアップ用のスクリプト
│  │  ├─ dify.cmd / dify.ps1                               日常の操作用のスクリプト
│  │  ├─ settings.psd1                                     任意の設定（ポートなど）
│  │  └─ common.ps1                                        共通処理
│  └─ images/                                              文書で使う SVG の図（日本語版は *.ja-JP.svg）
├─ research/
│  ├─ dify-on-wslc-status.ja-JP.md                         調査状況と判断の記録
│  ├─ wslc-compose-support-and-dify-1.20.0-feasibility.ja-JP.md   wslc-compose のサポート範囲と制限
│  └─ wslc-mount-limit-investigation.ja-JP.md              wslc 3.0.5 のマウント上限の調査
├─ dify/                                                   Dify 1.21.0 の clone（手順書の操作で作られる。このリポジトリには含めない）
├─ README.ja-JP.md
└─ LICENSE.txt
```

## 既知の制約

- **wslc-compose は、個人の開発者が中心となって開発しているオープンソースのプロジェクトで、バージョンが 1.0 未満（0.x 系）の開発段階です。** 0.x 系では、バージョンアップで仕様が変わることがあります。2026 年 12 月 19 日時点の最新版は 0.7.2 で、本プロジェクトはこのバージョンで検証しています。新しいバージョンでは挙動が変わる可能性があるため、手順書では `wslc-compose==0.7.2` に固定して導入します。Microsoft 純正の Compose 対応ではありません。純正の対応は開発中です。
- **`.env` が効かない値があります。** wslc-compose 0.7.2 は、Dify の `envs/**/*.defaults` に書かれた `${...}` を、ルートの `.env` の値で展開しません。そのため、`.env` に書いても効かない値があります。override と手順書で対処しています（手順書の付録 A）。
- **多段プロキシは Basic 認証だけに対応しています。** NTLM / Kerberos が必要なプロキシには使えません。また、TLS を復号して検査するプロキシの環境では、コンテナーに社内のルート CA 証明書が必要になりますが、まだ対応していません。
- **ハイブリッド検索は、既定では有効になりません。** Dify の画面で、ナレッジごと（または知識検索ノードごと）に選びます。

## wslc-compose とは

[**wslc-compose**](https://github.com/bacarndiaye/wslc-compose)（[PyPI](https://pypi.org/project/wslc-compose/)）は、WSL コンテナー（`wslc`）で Compose ファイルを使えるようにするツールです。[Bacar Ndiaye さん（@bacarndiaye）](https://github.com/bacarndiaye) が開発し、MIT License で公開しています。

Microsoft の `wslc` は、`docker run` のようにコンテナーを 1 つずつ操作できますが、Compose ファイルにはまだ対応していません。wslc-compose は、この足りない部分を補います。

- **既存の Compose ファイルをそのまま読み込む：** `docker-compose.yaml` / `compose.yaml` を読み込み、`.env` による変数の展開、override、プロファイル、`include`、`extends` を処理して、実行する内容を組み立てます。
- **素の `wslc` コマンドを実行する：** ネットワークとボリュームを作り、`depends_on` の順にコンテナーを起動します。必要な場合は、ヘルスチェックが通るまで待ちます。
- **デーモンも状態ファイルも持たない：** プロジェクトの状態はコンテナーのラベルで管理します。次に `up` したときは、変更のないコンテナーをそのまま残します。
- **中身が見える：** `--dry-run` を付けると、実行する `wslc` コマンドをすべて表示します。Compose が裏で何をしているかを学ぶのにも役立ちます。
- **`docker compose` と同じ感覚で使える：** `wslc` のラッパーを導入するので、`wslc compose up -d`、`ps`、`logs`、`exec`、`down` などのコマンドが使えます。

本プロジェクトでは、wslc-compose 0.7.2 を使っています。サポートされている範囲と制約、本プロジェクトでの対処方法は、[research/wslc-compose-support-and-dify-1.20.0-feasibility.ja-JP.md](research/wslc-compose-support-and-dify-1.20.0-feasibility.ja-JP.md) にまとめています（0.7.1 時点の調査。0.7.2 でも制約と対処は同じです）。

## 謝辞

[wslc-compose](https://github.com/bacarndiaye/wslc-compose) を開発・公開している **Bacar Ndiaye さん** とコントリビューターの皆さんに、心から感謝します。Dify のように規模の大きな構成を、Docker Desktop を使わずに WSL コンテナーで動かせたのは、このツールのおかげです。丁寧な README、wslc のプレビュー版で起きる問題の記録、そして `--dry-run` の出力が、本プロジェクトの調査を大きく助けてくれました。

あわせて、[Dify](https://github.com/langgenius/dify) の開発チームと、[WSL コンテナー](https://learn.microsoft.com/windows/wsl/wsl-container) を提供している Microsoft の WSL チームにも感謝します。

## ライセンス

このリポジトリの内容（文書、override ファイル、スクリプト、図）は、[MIT License](LICENSE.txt) で公開しています。Copyright (c) 2026 potofo.

手順書で使う次のソフトウェアは、それぞれのライセンスで配布されています。このリポジトリには含まれていません。

- [Dify](https://github.com/langgenius/dify)：Dify Open Source License（Apache License 2.0 をもとにしたもの）。`dify/` フォルダは、手順書の操作で作られる clone です。
- [wslc-compose](https://github.com/bacarndiaye/wslc-compose)：MIT License
- コンテナーイメージ（Elasticsearch、PostgreSQL、Redis、nginx、Squid など）：それぞれのライセンス

「Dify」は、その権利者の商標です。本プロジェクトは、LangGenius、Microsoft、Cisco とは関係がなく、これらの企業の承認を受けたものでもありません。
