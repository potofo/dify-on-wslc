# Dify on WSLC — 調査状況

更新：2026-12-19

## 目的と現時点の判断

社内の Dify ハンズオンで、参加者ごとの Ubuntu・コンテナ環境の準備や、社内プロキシ・端末セキュリティ製品による中断を減らしたい。

- **検証候補（有力）：** オープンソースのツール `bacarndiaye/wslc-compose`（個人の開発者が中心となって開発）を使い、PowerShell から Dify を起動する。Ubuntu を参加者が個別に導入したり、Docker Desktop を用意したりする必要がない。Windows ネイティブのコンテナではなく、対応 WSL（3.0.5 以上）と `wslc.exe` が必要。[1][2]
  - **個人の検証 PC で、Dify 1.20.0 の起動と基本的な利用まで確認できた。** 手順書どおりに起動し、画面からの初期設定、プラグイン（OpenRouter）、日本語ナレッジ（Elasticsearch + kuromoji）、チャットの実行、ハイブリッド検索まで動いた。詳細は [実行結果](../operations/Dify-1.20.0-wslc-compose-execution-report.ja-JP.md)。
  - **Dify 1.21.0 への追従と wslc-compose 0.7.2 での再検証（2026-12-19）：** `1.20.0..1.21.0` の `docker/` 差分を確認し、新設された `external-agents` プロファイル用サービス `worker_external_agents` への対応を override に追加、手順書・README・スクリプト・図版を Dify 1.21.0 / wslc-compose 0.7.2 向けに更新した。ローカルの `dify/`（タグ `1.21.0`）および wslc-compose 0.7.2 で `config`、`--dry-run up -d`（バインドマウント 5 件・コンテナー 16 個・`VECTOR_STORE=elasticsearch-ja`・`1.21.0` / `0.6.17-local` イメージ。`external-agents` 併用時もマウント 5 件を維持）、`ps`、`up -d`、および個人の検証 PC での実起動・API 応答まで検証完了した。
  - Docker Compose と完全に同等ではない。差は override と手順書で吸収している（下の「確認済みの範囲」）。
- **配布の代替案：** Docker Engine と Dify をセットアップした WSL ディストリビューションを社内配布し、`wsl --import` で取り込む。こちらも WSL の利用許可が前提。未検証。[9]
- **次の判断材料：** 会社 PC（Cisco SSE 環境）で同じ手順が通るか。社内プロキシの認証方式と TLS 検査が、最大の不確定要素。

## 成果物

| 文書 | 内容 |
| --- | --- |
| [起動手順](../operations/Dify-wslc-compose-setup-guide.ja-JP.md) | 前提ソフトウェア（WSL 3.0.5+、git、uv）、`wslc compose` による導入・運用（Dify 1.21.0 向け）、付録（設定変更、社内ネットワーク対策、便利スクリプト）。自律型 AI エージェントでも実行できる |
| [override ファイル](../operations/dify-wslc/docker-compose.override.yaml) | Dify のファイルを変えずに、wslc 向けの調整と社内向けの対策を加える |
| [検証結果](../operations/Dify-1.20.0-wslc-compose-verification-report.ja-JP.md) | 手順書の全章のドライラン検証 |
| [実行結果](../operations/Dify-1.20.0-wslc-compose-execution-report.ja-JP.md) | 検証 PC での実際の起動と、利用者による画面での動作確認 |
| [wslc-compose の調査](wslc-compose-support-and-dify-1.20.0-feasibility.ja-JP.md) / [マウント上限の調査](wslc-mount-limit-investigation.ja-JP.md) | wslc-compose のサポート範囲と制限、マウント上限の実機調査 |

## 確認済みの範囲（個人の検証 PC、2026-12-06）

検証 PC：Windows 11 Pro 26300、WSL / wslc 3.0.5.0、wslc-compose 0.7.1、社内プロキシなし、Cisco Secure Client なし。

| 項目 | 結果 |
| --- | --- |
| 起動 | `wslc compose up -d` で 15 コンテナーが起動（初回は約 24 分。大半はイメージ約 9 GB の取得）。api・DB・Elasticsearch などは healthy |
| 画面と初期設定 | `http://localhost/install` で管理者を作成できた。起動直後の 1〜2 分は、画面がタイムアウトしたり、API が 502 を返したりする |
| プラグインとモデル | OpenRouter プラグインのインストール、埋め込みモデルの登録、チャットフロー（知識検索 → LLM → 回答）の実行が成功した |
| 日本語ナレッジ | ベクトルストアを `elasticsearch-ja` に変更。kuromoji で日本語が単語に分割され、ナレッジのインデックスに日本語のアナライザーが設定された。検索テストでハイブリッド検索が動いた |
| データの保持 | `stop` / `start`、`down` / `up -d`、利用者による作り直しの後も、アカウント・ナレッジ・アプリ・実行履歴が残った（データは VM の仮想ディスク上の名前付きボリューム） |
| バックアップ | `pg_dump` と `wslc cp` で取り出せた |
| マウント上限 | 約 15 件の上限は、wslc 3.0.5.0 では再現しなかった（同時 30 件・累計 50 件）。override で、Windows フォルダのマウントを 26 件から 5 件に減らしている |
| AI エージェントによる実行 | 手順書のコマンドを AI エージェント（Claude Code）が実行して、導入と起動ができた |
| 所要時間 | 下の「所要時間の目安」を参照 |

### 所要時間の目安

検証 PC での実測をもとにした目安。詳細は、手順書の「所要時間の目安」と、[実行結果](../operations/Dify-1.20.0-wslc-compose-execution-report.ja-JP.md) の「9. 所要時間（実測）」にある。

| 場面 | 所要時間 | 内訳・根拠 |
| --- | --- | --- |
| 初めての導入（1 人） | **約 1 時間 30 分** | 人の作業が約 60 分（手順書を読む、ツールの導入、設定、画面での初期設定）、待ち時間が約 30 分 |
| うち初回の起動 | 約 25 分 | 実測 約 24 分（1,439 秒）。大半はイメージ（合計約 9 GB）の取得で、回線の速さによって大きく変わる |
| うち画面での初期設定 | 約 20〜30 分 | 実施した利用者の実績で約 20 分（管理者の作成 → プラグインとモデルの登録 → ナレッジの作成 → チャットの実行） |
| 2 回目以降の起動 | 数分〜約 4 分 ＋ 画面が応答するまで 1〜2 分 | `down` の後の `up -d` が実測 約 3 分 40 秒 |

**ハンズオンの計画への影響：** 所要時間の大半は、イメージの取得と画面での初期設定である。当日にイメージを取得すると、参加者全員が同時に約 9 GB を取得することになり、社内回線への負荷と待ち時間が大きくなる。イメージを事前に配布するか、事前に導入を済ませてもらう前提で計画するのがよい（「採用判断に効くリスク」の「イメージの配布」）。

### wslc-compose / Dify の差を吸収した点（override と手順書で対処済み）

- **`.env` が効かないキーがある：** wslc-compose 0.7.2（0.7.1 と同様）は、`envs/**/*.defaults` の `${KEY-既定値}` を `.env` から展開しない。`VECTOR_STORE`、SSRF の許可リスト、`PIP_MIRROR_URL` などは、override の `environment` で `.env` の値を渡している。ポートや URL は PowerShell の環境変数で渡す。
- **`wslc compose` が既定の PATH では動かない：** 本物の `wslc.exe` が先に見つかるため、PowerShell のプロファイルで PATH を調整する。
- **Elasticsearch：** VM の `vm.max_map_count` が 65530 で変更できないため、`node.store.allow_mmap=false` を設定した。
- **Windows 再起動後の自動復帰：** wslc 3.0.5 以上で `restart: always` が効く設計（実際の再起動での確認は未実施）。

### 社内向けに追加した対策（検証 PC では仕組みの確認まで）

- **ネットワークのアドレス帯の固定：** Cisco Secure Client が `172.16.0.0/12` を社内宛てにルーティングする環境での衝突を避けるため、Dify のネットワークを `10.250.0.0/24`〜に固定した。
- **plugin_daemon の通信を ssrf_proxy 経由にする：** Dify 1.20.0 の plugin_daemon は SSRF プロキシを使わず、直接外部に通信していた（ソースと実機で確認）。`HTTP(S)_PROXY` を設定し、SSRF 対策と許可リストを適用した。
- **PyPI ミラーの自動選択を無効化：** plugin_daemon は既定で、起動のたびに中国の PyPI ミラー（aliyun・清華大学）に接続し、速ければプラグインの依存パッケージをそこから取得する。実起動でもミラーへの接続を確認したため、`PIP_MIRROR_AUTO_DETECT=false` にして、取得元を pypi.org に固定した。
- **多段プロキシ：** `.env` に社内プロキシを指定すると、ssrf_proxy から社内プロキシへ転送する（イントラ内の Azure OpenAI / Microsoft Foundry に到達するため）。社内プロキシ役の Squid を立てて、中継が動くことを確認した。

## 採用判断に効くリスク（未確認）

- **社内プロキシの認証方式：** Squid から社内プロキシに渡せるのは Basic 認証だけ。NTLM / Kerberos が必須の場合、多段プロキシの方法は使えない。
- **TLS 検査：** Cisco SSE や社内プロキシが TLS を復号する場合、各コンテナーに社内のルート CA 証明書が必要になる（未対応）。
- **イメージの配布：** イメージは合計約 9 GB。当日に外部レジストリから取得すると、時間がかかり（検証 PC で約 24 分）、社内回線に負荷がかかる。`wslc save` / `wslc load` などでの事前配布は未検証。Elasticsearch は、コンテナーを作るたびに日本語解析プラグインをインターネットから取得する。
- **社内 PC のビルドとポリシー：** WSL のバージョン、`wslc` の利用可否、実行ポリシー（グループポリシーで制限されていないか）。
- **wslc-compose の保守：** 個人の開発者が中心のオープンソースのプロジェクトで、バージョンが 1.0 未満（0.x 系）の開発段階。2026 年 12 月 19 日時点の最新版 0.7.2 で再検証し、手順書ではこのバージョンに固定している（0.7.1 → 0.7.2 の変更は `extra_hosts: host-gateway` による Windows ホスト向けループバックリレー対応）。Microsoft 純正の `wslc compose` は開発中で、提供時期は未定。[1]

## 次のステップ：会社 PC 1 台での合格基準

手順書：[operations/Dify-wslc-compose-setup-guide.ja-JP.md](../operations/Dify-wslc-compose-setup-guide.ja-JP.md)。会社 PC で確かめる項目の詳細は、[検証結果](../operations/Dify-1.20.0-wslc-compose-verification-report.ja-JP.md) の 5 章と、手順書の付録 G-6 にある。

| 合格基準 | 検証 PC | 会社 PC |
| --- | --- | --- |
| 情シス承認のもと、WSL と `wslc.exe` のバージョンを記録し、参加者と同じ一般ユーザー権限で起動できる | ✅（WSL 3.0.5.0、【通常モード】） | 未 |
| 必要なコンテナイメージの社内配布方法を試し、外部レジストリへの当日ダウンロードなしで起動できる | 未（外部レジストリから取得） | 未 |
| 初期化・マウント・サービス間通信が通り、Windows 側のブラウザから Dify にアクセスできる | ✅ | 未 |
| 通常の社内ネットワーク設定で、必要なプラグインとモデル API を使う演習を 1 本完走できる | ✅（社内ネットワークなし。OpenRouter 経由） | 未（Cisco SSE、社内プロキシ、イントラの Azure OpenAI） |
| Windows の再起動後、同じユーザー権限で再起動し、作成済みのワークフローや DB のデータが残る | 一部（コンテナーの作り直し後もデータが残ることは確認。Windows の再起動は未実施） | 未 |

以上が会社 PC で通れば、WSLC 版を配布候補にする。社内プロキシの認証方式や TLS 検査で詰まる場合は、ネットワーク管理者と例外設定を相談するか、Docker Engine と Dify を同梱した WSL イメージ案を検討する。WSL 自体が許可されない端末には、どちらの案も使えない。

## Sources

[1] https://github.com/bacarndiaye/wslc-compose
[2] https://pypi.org/project/wslc-compose/0.7.2
[6] https://github.com/langgenius/dify/blob/1.20.0/docker/docker-compose.yaml
[7] https://github.com/langgenius/dify/blob/1.21.0/docker/docker-compose.yaml
[9] https://learn.microsoft.com/windows/wsl/use-custom-distro
