# Dify on wslc の任意設定。
# すべてコメントアウトしたままなら、Dify の既定値（ポート 80 / 443 / 5003）で起動する。
# 変更したら、dify.cmd up を実行し直す（変更を検知して、コンテナーを作り直す）。
@{
    # --- ポート（他のソフトと衝突するときだけ変更する） ---
    # HttpPort        = 8080     # ブラウザで開くポート。関連する URL（WebSocket など）も自動で合わせる
    # HttpsPort       = 8443
    # PluginDebugPort = 15003

    # --- その他の Dify の設定（上級者向け） ---
    # dify\docker\envs\**\*.defaults に書かれているキーは、dify\docker\.env に書いても反映されない
    # （wslc-compose 0.7.1 の制約）。ここに書くと反映される。
    Env = @{
        # CONSOLE_API_URL = 'http://dify.example.local'
    }
}
