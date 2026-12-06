# setup.ps1 と dify.ps1 の共通処理（Windows PowerShell 5.1 / PowerShell 7 対応）
# このファイルは直接実行しない。

Set-StrictMode -Version 2.0

$script:Root         = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$script:DifyDir      = Join-Path $script:Root 'dify'
$script:DockerDir    = Join-Path $script:DifyDir 'docker'
$script:OverrideSrc  = Join-Path $PSScriptRoot 'docker-compose.override.yaml'
$script:SettingsFile = Join-Path $PSScriptRoot 'settings.psd1'
$script:StateDir     = Join-Path $PSScriptRoot '.state'
$script:EnvStateFile = Join-Path $script:StateDir 'env-fingerprint.txt'
$script:WslcExe      = 'C:\Program Files\WSL\wslc.exe'
$script:MinWslc      = [version]'3.0.5'
$script:PinnedCompose = '0.7.1'

function Write-Step([string]$Message) { Write-Host ''; Write-Host "== $Message" -ForegroundColor Cyan }
function Write-Ok([string]$Message)   { Write-Host "  [OK] $Message" -ForegroundColor Green }
function Write-Warn2([string]$Message) { Write-Host "  [注意] $Message" -ForegroundColor Yellow }
function Write-Ng([string]$Message)   { Write-Host "  [NG] $Message" -ForegroundColor Red }

function Get-DifySettings {
    if (Test-Path -LiteralPath $script:SettingsFile) {
        return Import-PowerShellDataFile -LiteralPath $script:SettingsFile
    }
    return @{}
}

function Get-SettingValue($Settings, [string]$Name, $Default) {
    if ($Settings.ContainsKey($Name) -and $null -ne $Settings[$Name]) { return $Settings[$Name] }
    return $Default
}

# settings.psd1 から、wslc-compose に渡す環境変数を組み立てる。
# wslc-compose 0.7.1 は envs\**\*.defaults を展開するときにルート .env を参照しないため、
# 既定値と異なる値は、すべてプロセスの環境変数で渡す。
function Get-DifyEnvironment($Settings) {
    $result = [ordered]@{}
    $http = [int](Get-SettingValue $Settings 'HttpPort' 80)
    if ($http -ne 80) {
        $base = "localhost:$http"
        $result['EXPOSE_NGINX_PORT']      = "$http"
        $result['NEXT_PUBLIC_SOCKET_URL'] = "ws://$base"
        $result['TRIGGER_URL']            = "http://$base"
        # wslc-compose 0.7.1 は ${ENDPOINT_URL_TEMPLATE-...{hook_id}} の閉じ括弧を誤判定し、
        # 値の末尾に "}" を 1 つ付け足す。そのため、ここでは "}" を付けずに渡す。
        $result['ENDPOINT_URL_TEMPLATE']  = "http://$base/e/{hook_id"
    }
    $https = [int](Get-SettingValue $Settings 'HttpsPort' 443)
    if ($https -ne 443) { $result['EXPOSE_NGINX_SSL_PORT'] = "$https" }
    $plugin = [int](Get-SettingValue $Settings 'PluginDebugPort' 5003)
    if ($plugin -ne 5003) { $result['EXPOSE_PLUGIN_DEBUGGING_PORT'] = "$plugin" }
    $extra = Get-SettingValue $Settings 'Env' @{}
    foreach ($key in ($extra.Keys | Sort-Object)) { $result[[string]$key] = [string]$extra[$key] }
    return $result
}

function Set-DifyEnvironment($Environment) {
    foreach ($key in $Environment.Keys) {
        [Environment]::SetEnvironmentVariable($key, $Environment[$key], 'Process')
    }
}

function Get-EnvFingerprint($Environment) {
    $text = ($Environment.Keys | Sort-Object | ForEach-Object { "$_=$($Environment[$_])" }) -join "`n"
    $sha = [Security.Cryptography.SHA256]::Create()
    $bytes = $sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($text))
    return -join ($bytes | ForEach-Object { $_.ToString('x2') })
}

function Get-DifyPorts($Settings) {
    return [ordered]@{
        'HTTP'                 = [int](Get-SettingValue $Settings 'HttpPort' 80)
        'HTTPS'                = [int](Get-SettingValue $Settings 'HttpsPort' 443)
        'プラグインのデバッグ' = [int](Get-SettingValue $Settings 'PluginDebugPort' 5003)
    }
}

function Test-ComposeInstalled {
    return [bool](Get-Command wslc-compose -ErrorAction SilentlyContinue)
}
