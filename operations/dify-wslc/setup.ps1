# Dify on wslc の初期セットアップ。setup.cmd から呼び出す。
# 何度実行してもよい（既存の .env は保持する）。

. (Join-Path $PSScriptRoot 'common.ps1')
$ErrorActionPreference = 'Continue'
$failed = $false

Write-Step '1/5 前提ソフトウェアの確認'
if (Test-Path -LiteralPath $WslcExe) {
    $wslcText = (& $WslcExe --version | Select-Object -First 1) -as [string]
    $wslcVer = [version](($wslcText -replace '[^\d.]', '').Trim('.'))
    if ($wslcVer -ge $MinWslc) { Write-Ok "wslc $wslcVer" }
    else { Write-Ng "wslc $wslcVer は古い。WSL を $MinWslc 以上に更新する（wsl --update）"; $failed = $true }
} else {
    Write-Ng "wslc.exe が見つからない。WSL $MinWslc 以上をインストールする（wsl --update）"; $failed = $true
}
if (Get-Command git -ErrorAction SilentlyContinue) { Write-Ok ((git --version) -as [string]) }
else { Write-Ng 'git が見つからない'; $failed = $true }
if (Test-ComposeInstalled) {
    $composeVer = ((wslc-compose --version) -as [string]) -replace '^wslc-compose\s*', ''
    if ($composeVer -eq $PinnedCompose) { Write-Ok "wslc-compose $composeVer" }
    else { Write-Warn2 "wslc-compose $composeVer（手順書の検証は $PinnedCompose で実施）" }
} else {
    Write-Ng 'wslc-compose が見つからない。手順書の「2. ツールの導入」を実行する'; $failed = $true
}
if (Test-Path -LiteralPath (Join-Path $DockerDir 'docker-compose.yaml')) {
    $tag = (git -C $DifyDir describe --tags 2>$null) -as [string]
    Write-Ok "Dify: $DifyDir（$tag）"
} else {
    Write-Ng "Dify が見つからない: $DockerDir\docker-compose.yaml。手順書の「3. Dify の取得」を実行する"; $failed = $true
}
if ($failed) { Write-Host ''; Write-Ng 'セットアップを中止した。上の [NG] を解消してから再実行する'; exit 1 }

Write-Step '2/5 docker-compose.override.yaml の配置'
$overrideDst = Join-Path $DockerDir 'docker-compose.override.yaml'
if ((Test-Path -LiteralPath $overrideDst) -and
    ((Get-FileHash -LiteralPath $overrideDst).Hash -eq (Get-FileHash -LiteralPath $OverrideSrc).Hash)) {
    Write-Ok '配置済み（最新）'
} else {
    Copy-Item -LiteralPath $OverrideSrc -Destination $overrideDst -Force
    Write-Ok "コピーした: $overrideDst"
}

Write-Step '3/5 .env の作成'
$envPath = Join-Path $DockerDir '.env'
if (Test-Path -LiteralPath $envPath) {
    $lines = @(Get-Content -LiteralPath $envPath)
    if (-not ($lines -match '^DIFY_AGENT_LOCAL_SANDBOX_AUTH_TOKEN=\S+')) {
        Write-Ng ".env の DIFY_AGENT_LOCAL_SANDBOX_AUTH_TOKEN が空。.env を削除して再実行する"; exit 1
    }
    if (-not ($lines -match '^COMPOSE_PROJECT_NAME=')) {
        [IO.File]::AppendAllText($envPath, "`nCOMPOSE_PROJECT_NAME=dify`n")
        Write-Ok '既存の .env に COMPOSE_PROJECT_NAME=dify を追記した'
    } else {
        Write-Ok '作成済み（変更しない）'
    }
} else {
    $bytes = New-Object byte[] 32
    [Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($bytes)
    $token = -join ($bytes | ForEach-Object { $_.ToString('x2') })
    $lines = @(Get-Content -LiteralPath (Join-Path $DockerDir '.env.example')) `
        -replace '^DIFY_AGENT_LOCAL_SANDBOX_AUTH_TOKEN=.*$', "DIFY_AGENT_LOCAL_SANDBOX_AUTH_TOKEN=$token" `
        -replace '^COMPOSE_PROFILES=.*$', 'COMPOSE_PROFILES=elasticsearch-ja,postgresql,collaboration'
    $lines += '', '# Vector store: Elasticsearch with the Japanese analyzer (kuromoji)', 'VECTOR_STORE=elasticsearch-ja'
    $lines += '', '# Compose project name (otherwise the folder name "docker" is used)', 'COMPOSE_PROJECT_NAME=dify'
    [IO.File]::WriteAllText($envPath, (($lines -join "`n") + "`n"))
    Write-Ok "作成した: $envPath（トークンを生成済み）"
}

Write-Step '4/5 設定とポートの確認'
$settings = Get-DifySettings
$difyEnv = Get-DifyEnvironment $settings
Set-DifyEnvironment $difyEnv
if ($difyEnv.Count -eq 0) { Write-Ok 'settings.psd1：既定値のまま' }
else { foreach ($k in $difyEnv.Keys) { Write-Ok "settings.psd1：$k = $($difyEnv[$k])" } }
$ports = Get-DifyPorts $settings
foreach ($name in $ports.Keys) {
    $p = $ports[$name]
    $listen = Get-NetTCPConnection -State Listen -LocalPort $p -ErrorAction SilentlyContinue
    if ($listen) {
        $procs = ($listen | ForEach-Object { (Get-Process -Id $_.OwningProcess -ErrorAction SilentlyContinue).ProcessName } | Sort-Object -Unique) -join ', '
        Write-Warn2 "$name のポート $p は使用中（$procs）。Dify が起動済みなら問題ない。そうでなければ settings.psd1 でポートを変える"
    } else {
        Write-Ok "$name のポート $p は空いている"
    }
}

Write-Step '5/5 設定の検証（コンテナーは起動しない）'
Push-Location -LiteralPath $DockerDir
try {
    $configOut = & wslc-compose config 2>&1 | ForEach-Object { "$_" }
    if ($LASTEXITCODE -ne 0) {
        $configOut | Where-Object { $_ -match 'error' } | ForEach-Object { Write-Host "    $_" }
        Write-Ng 'wslc-compose config が失敗した'; exit 1
    }
    Write-Ok 'compose ファイルを読み込めた'
    $dry = & wslc-compose --dry-run up -d 2>&1 | ForEach-Object { "$_" }
    if ($LASTEXITCODE -ne 0) { Write-Ng 'wslc-compose --dry-run up が失敗した'; exit 1 }
    $binds = @($dry | Where-Object { $_ -like '+ *' } | ForEach-Object { [regex]::Matches($_, ' -v (\S+)') } |
        ForEach-Object { $_.Groups[1].Value } | Where-Object { $_ -match '^[A-Za-z]:\\' })
    $profilesLine = @(Get-Content -LiteralPath $envPath) -match '^COMPOSE_PROFILES=' | Select-Object -Last 1
    $expected = if ($profilesLine -match 'elasticsearch') { 5 } else { 4 }   # Elasticsearch keeps 1 entrypoint-file mount
    if ($binds.Count -eq $expected) { Write-Ok "Windows フォルダのマウント：$($binds.Count) 件（想定どおり）" }
    else { Write-Warn2 "Windows フォルダのマウント：$($binds.Count) 件（想定は $expected 件。override が効いているか確認する）" }
    $vectorLine = @(Get-Content -LiteralPath $envPath) -match '^VECTOR_STORE=' | Select-Object -Last 1
    if ($vectorLine) {
        $vector = ($vectorLine -split '=', 2)[1]
        $apiLine = $dry | Where-Object { $_ -like '+ *' -and $_ -match '--name dify-api-1 ' } | Select-Object -First 1
        if ($apiLine -match "-e VECTOR_STORE=$([regex]::Escape($vector))(\s|$)") { Write-Ok "ベクトルストア：$vector（api に渡ることを確認）" }
        else { Write-Warn2 "ベクトルストア：.env は $vector だが、api に渡っていない。override が最新か確認する" }
    }
} finally {
    Pop-Location
}

Write-Host ''
Write-Host 'セットアップ完了。次のコマンドで起動する：' -ForegroundColor Green
Write-Host '  .\dify.cmd up'
Write-Host "  （または $DockerDir で wslc compose up -d --wait-timeout 600）"
exit 0
