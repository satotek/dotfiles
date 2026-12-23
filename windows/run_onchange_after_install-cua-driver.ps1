# このファイルの内容が変わったときだけ、設定ファイルを配った後に実行される。
# 公式スキルは既にあるエージェントのフォルダにだけリンクされるので、配置より後に動かす。
# chezmoi は Windows PowerShell 5.1 で実行するので、日本語が化けないよう BOM 付き UTF-8 で保存する。
# 導入済みの本体には触らない。更新は `cua-driver update --apply` と `cua-driver skills update` で行う。

$version = '0.85.0'
$exe = Join-Path $env:LOCALAPPDATA 'Programs\Cua\cua-driver\bin\cua-driver.exe'

# 利用統計は既定で有効なので、インストーラが送る導入イベントも含めて止める。
$env:CUA_DRIVER_RS_TELEMETRY_ENABLED = 'false'

if (-not (Test-Path $exe)) {
    Write-Host "Installing cua-driver $version"
    $installer = Join-Path ([IO.Path]::GetTempPath()) "cua-driver-install-$PID.ps1"
    try {
        $url = "https://raw.githubusercontent.com/trycua/cua/cua-driver-rs-v$version/libs/cua-driver/scripts/install.ps1"
        Invoke-WebRequest $url -OutFile $installer -UseBasicParsing -ErrorAction Stop
        # インストーラは失敗時に exit するので別プロセスで動かす。
        # 常駐と MCP 登録はメモリを使い続けるため入れない。
        $env:CUA_DRIVER_RS_VERSION = $version
        $shell = (Get-Process -Id $PID).Path
        & $shell -NoProfile -ExecutionPolicy Bypass -File $installer -NoAutoStart -NoConnect -NoTest
    } catch {
        Write-Warning "cua-driver: $_"
    } finally {
        Remove-Item $installer -ErrorAction SilentlyContinue
    }
}

# 設定の配置は終わっているので、失敗しても知らせるだけにする。
if (-not (Test-Path $exe)) {
    Write-Warning 'cua-driver を導入できなかった。'
    exit 0
}

& $exe telemetry disable | Out-Null
& $exe skills install
if ($LASTEXITCODE -ne 0) {
    Write-Warning 'cua-driver の公式スキルを導入できなかった。'
}
exit 0
