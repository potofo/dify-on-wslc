# wslc ボリュームマウント上限（15件）問題 実機調査レポート

- 調査日: 2026-12-06
- 対象: WSL containers CLI `wslc`（WSL 3.0.5.0）
- 目的: Dify を `wslc-compose` で起動する前に、「1セッションあたりのマウントは約15件まで」という制限が今も残っているかを確かめる

---

## 1. 背景

Dify の標準構成（docker-compose）では、マウントが **28件** あります（フォルダ・ファイルの共有が26件、ボリュームが2件）。

wslc のプレビュー版には、セッションあたりのマウントを約15件に制限する上限があったと報告されています。この上限が残っていると、Dify の入口になる nginx などのコンテナが起動できず、ブラウザから Dify を開けません。

### 公開情報で確認できたこと

| 情報源 | 内容 |
|---|---|
| wslc-compose README（PyPI / GitHub、最新 0.7.1、2026-11-16 公開） | 「現行プレビュー版の制限」として、セッションあたり約15件の上限を記載。エラーは `Too many volumes have been mounted (limit: 15)` / `0x8007000e`。`wslc build` もビルドコンテキストをマウントするため上限に数えられる。回避策は `wsl --shutdown` によるセッションのリセット。「Microsoft は修正すると言っている」とあるが、出典は示されていない |
| microsoft/WSL issue #40948（Compose support in WSLc） | コミュニティのコメントに、約15件の上限で `wslc build` も失敗すること、詰まったセッションは WslService を再起動しないと戻らないことが書かれている |
| Microsoft 公式ブログ「WSLC Architecture deep dive」（2026-09-29） | マウントの仕組み（virtiofs 共有を VM 内の `/mnt` 以下に作り、コンテナに bind mount する）だけを説明。件数の上限には触れていない |
| WSL 3.0.5 リリースノート | 上限や `0x8007000e` に関する記載なし |

**公開情報だけでは、GA 版や 3.0.x でこの上限が緩和されたかを判断できなかった**ため、実機で確かめることにした。

---

## 2. 検証環境

- OS: Windows（PowerShell 5.x）
- WSL / wslc: 3.0.5.0
- テスト用イメージ: `alpine:latest`
- マウント元: `C:\wslc-mnt-test\` 以下のフォルダとファイル

> 補足: `wsl --version` の出力は今回記録していません。issue などに転載する場合は、取得して追記してください。

---

## 3. 検証内容と結果

### テスト1: 同時に20件のディレクトリをマウント

コンテナ1個につきディレクトリを1件マウントし、20個のコンテナを順に起動した。

```powershell
mkdir C:\wslc-mnt-test -Force | Out-Null
for ($i = 1; $i -le 20; $i++) {
  mkdir "C:\wslc-mnt-test\d${i}" -Force | Out-Null
  wslc run -d --name "mt${i}" -v "C:\wslc-mnt-test\d${i}:/data" alpine sleep 600
  if ($LASTEXITCODE -ne 0) { "失敗: ${i} 件目"; break }
}
wslc container list
```

**結果: 成功。** 20個のコンテナがすべて `Up` になり、15件目を超えてもエラーは出なかった。

### テスト2: 作り直しのあと、同時に30件をマウント（累計50件）

テスト1のコンテナを削除したあと、同じセッションで次の30件をマウントした。

- ディレクトリ 20件（コンテナ内から書き込み）
- 単体ファイル 10件（コンテナ内から読み取り）

```powershell
for ($i = 1; $i -le 20; $i++) { wslc rm -f "mt${i}" 2>$null }

for ($i = 1; $i -le 30; $i++) {
  if ($i -le 20) {
    mkdir "C:\wslc-mnt-test\d${i}" -Force | Out-Null
    $src = "C:\wslc-mnt-test\d${i}"; $dst = "/data"
    $cmd = "echo ok${i} > /data/hello.txt; sleep 600"
  } else {
    Set-Content "C:\wslc-mnt-test\f${i}.conf" "conf${i}"
    $src = "C:\wslc-mnt-test\f${i}.conf"; $dst = "/etc/test.conf"
    $cmd = "cat /etc/test.conf; sleep 600"
  }
  wslc run -d --name "mt${i}" -v "${src}:${dst}" alpine sh -c $cmd | Out-Null
  if ($LASTEXITCODE -ne 0) { "失敗: ${i} 件目"; break }
}

(wslc container list | Select-String "mt\d+").Count
Get-Content C:\wslc-mnt-test\d20\hello.txt
wslc logs mt30
```

**結果: すべて期待どおり。**

| 確認項目 | 期待値 | 結果 |
|---|---|---|
| 起動中のテスト用コンテナ数 | 30 | **30** |
| ディレクトリマウント経由の書き込み（コンテナ→Windows） | `ok20` | **ok20** |
| ファイルマウント経由の読み取り（Windows→コンテナ） | `conf30` | **conf30** |

---

## 4. 結論

**WSL 3.0.5.0 の wslc では、「セッションあたり約15件」のマウント上限は再現しなかった。**

- 同時に30件（ディレクトリ20件＋単体ファイル10件）マウントしても成功した。Dify 標準構成の28件を上回る。
- 同じセッションで累計50件（20件＋30件）マウントしても、上限エラーは出なかった。作り直すたびに枠が減っていく挙動も、この範囲では見られなかった。
- ディレクトリ・単体ファイルのどちらでも、中身が Windows とコンテナの間で正しくやり取りされた。

wslc-compose README の「約15件の上限」は、プレビュー版のころの記述が更新されずに残っているものと考えられる。**Dify を wslc-compose で起動するうえで、マウント件数は障害にならないと判断する。**

---

## 5. 未検証の事項・留意点

- **1つのコンテナに15件以上マウントするケースは未検証。** 今回はすべてコンテナ1個につきマウント1件。Dify はマウントを複数のコンテナに分けて持ち、1コンテナあたりは数件なので、影響は小さいと見ている。
- **VHD ドライバの名前付きボリューム（`wslc volume create --driver vhd`）は未検証。** bind mount と同じ枠で数えられるかは確認していない。
- **長時間の運用は未検証。** 累計50件より多く作り直したときの挙動は確認していない。
- 上限の緩和について、Microsoft の公式な告知やリリースノートは見つかっていない。将来のバージョンで挙動が変わる可能性がある。

---

## 6. 後片付け

```powershell
for ($i = 1; $i -le 30; $i++) { wslc rm -f "mt${i}" 2>$null }
Remove-Item C:\wslc-mnt-test -Recurse -Force
```

---

## 7. 補足: PowerShell で `-v` を書くときの注意

`-v "C:\path\d$_:/data"` のように、変数の直後に `:` を書くとパースエラーになる（`$_:` が `$env:` と同じ「ドライブ名付きの変数」として解釈されるため）。

```
変数参照が無効です。':' が有効な変数名の文字の後に指定されませんでした。
```

変数名は `${i}` / `${_}` のように `{}` で囲むこと。

---

## 8. 参考

- wslc-compose（PyPI）: https://pypi.org/project/wslc-compose/
- microsoft/WSL issue #40948 Compose support in WSLc: https://github.com/microsoft/WSL/issues/40948
- WSLC Architecture deep dive（Microsoft Command Line Blog）: https://devblogs.microsoft.com/commandline/wslc-architecture-deep-dive/
- WSL 3.0.5 リリース: https://github.com/microsoft/WSL/releases/tag/3.0.5
- wslc の issue 報告先: https://github.com/microsoft/WSL/issues （WSLC 用の issue テンプレートあり）
