# Dify on wslc の操作。dify.cmd から呼び出す。
#   dify.cmd up | ps | logs [-f] [SERVICE] | stop | start | down [-v] | open | help
#   それ以外のサブコマンドは、そのまま wslc-compose に渡す（例：dify.cmd exec -T db_postgres psql -U postgres）。
#   先頭に --dry-run を付けると、実行せずに wslc のコマンドだけを表示する。

. (Join-Path $PSScriptRoot 'common.ps1')
$ErrorActionPreference = 'Continue'

$argv = @($args)
$dryRun = $false
if ($argv.Count -gt 0 -and $argv[0] -eq '--dry-run') { $dryRun = $true; $argv = @($argv | Select-Object -Skip 1) }

if ($argv.Count -eq 0 -or $argv[0] -in @('help', '-h', '--help', '/?')) {
    Write-Host @'
使い方: dify.cmd <コマンド>   （実行ポリシーが RemoteSigned なら .\dify.ps1 <コマンド> でもよい）
  up               起動（初回はイメージを取得する。設定の変更を検知したらコンテナーを作り直す）
  ps               状態の確認
  logs [-f] [名前]  ログの表示（例：dify.cmd logs -f api）
  stop / start     停止 / 再開（データは残る）
  down             コンテナーとネットワークを削除（データは残る）
  down -v          データも含めてすべて削除（確認あり）
  open             ブラウザで Dify を開く
  その他           wslc-compose にそのまま渡す（例：dify.cmd exec -T db_postgres psql -U postgres）
  --dry-run <コマンド>  実行せずに wslc のコマンドだけを表示する
'@
    exit 0
}

if (-not (Test-ComposeInstalled)) { Write-Ng 'wslc-compose が見つからない。手順書の「2. ツールの導入」を実行する'; exit 1 }
if (-not (Test-Path -LiteralPath (Join-Path $DockerDir '.env'))) { Write-Ng '.env がない。先に setup.cmd を実行する'; exit 1 }

$settings = Get-DifySettings
$difyEnv = Get-DifyEnvironment $settings
Set-DifyEnvironment $difyEnv

$command = $argv[0]
$rest = @($argv | Select-Object -Skip 1)
$extra = @()
$fingerprint = $null

switch ($command) {
    'open' {
        $port = (Get-DifyPorts $settings)['HTTP']
        $url = if ($port -eq 80) { 'http://localhost/' } else { "http://localhost:$port/" }
        Write-Host "ブラウザで開く: $url"
        if (-not $dryRun) { Start-Process $url }
        exit 0
    }
    'up' {
        if (-not ($rest -contains '-d' -or $rest -contains '--detach')) { $extra += '-d' }
        if (-not ($rest -contains '--wait-timeout')) { $extra += @('--wait-timeout', '600') }
        # wslc-compose は環境変数の変更を検知しないので、settings.psd1 が変わったら作り直す
        $fingerprint = Get-EnvFingerprint $difyEnv
        $previous = if (Test-Path -LiteralPath $EnvStateFile) { (Get-Content -LiteralPath $EnvStateFile -Raw).Trim() } else { $null }
        if ($previous -and $previous -ne $fingerprint -and -not ($rest -contains '--force-recreate')) {
            Write-Host 'settings.psd1 の変更を検知した。全コンテナーを作り直す（データは残る）' -ForegroundColor Yellow
            $extra += '--force-recreate'
        }
    }
    'down' {
        if (($rest -contains '-v' -or $rest -contains '--volumes') -and -not $dryRun) {
            Write-Host 'down -v は DB・アップロードファイル・プラグインを含むすべてのデータを削除する。' -ForegroundColor Yellow
            $answer = Read-Host '続けるには DELETE と入力'
            if ($answer -cne 'DELETE') { Write-Host '中止した'; exit 1 }
        }
    }
}

$composeArgs = @()
if ($dryRun) { $composeArgs += '--dry-run' }
$composeArgs += $command
$composeArgs += $extra
$composeArgs += $rest

Push-Location -LiteralPath $DockerDir
try {
    & wslc-compose @composeArgs
    $code = $LASTEXITCODE
} finally {
    Pop-Location
}

if ($command -eq 'up' -and -not $dryRun -and $code -eq 0) {
    New-Item -ItemType Directory -Force -Path $StateDir | Out-Null
    Set-Content -LiteralPath $EnvStateFile -Value $fingerprint -Encoding ascii
    $port = (Get-DifyPorts $settings)['HTTP']
    $url = if ($port -eq 80) { 'http://localhost/install' } else { "http://localhost:$port/install" }
    Write-Host ''
    Write-Host "起動した。初回はブラウザで $url を開いて管理者を作成する（dify.cmd open でも開ける）" -ForegroundColor Green
}
exit $code
