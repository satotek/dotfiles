#f45873b3-b655-43a6-b217-97c00aa0db58 PowerToys CommandNotFound module

# 起動を速くするため、実際のインポートは初回プロンプト時に遅らせる (末尾参照)。
$global:__winGetCommandNotFoundLoaded = $false
#f45873b3-b655-43a6-b217-97c00aa0db58

# PowerShell 7 の既定プロファイル。Linux/macOS の zsh 設定に近い操作感に揃える。
# 仕事用 PC だけの設定（PATH、curl の回避策、VM 用の関数など）は、
# 同じフォルダの profile.work.ps1 に書く。work を選んだ PC にだけ配られる。

$env:POWERSHELL_UPDATECHECK = 'Off'

# Colors
$PSStyle.FileInfo.Directory = "`e[38;2;137;180;250m"

# Aliases
# vi/vim -> nvim (nix の zsh.nix と揃える。PATH 上の Git 付属 vi より優先される)
Set-Alias -Name vi  -Value nvim
Set-Alias -Name vim -Value nvim
Set-Alias -Name lg  -Value lazygit
$env:EDITOR = 'nvim'
$env:VISUAL = 'nvim'

# yazi は Windows に file(1) が無いため、Git for Windows 同梱のものを使う。
# 既に YAZI_FILE_ONE が設定されている PC では、そちらを尊重する。
$git = Get-Command git -ErrorAction SilentlyContinue
if (-not $env:YAZI_FILE_ONE -and $git) {
    $gitFile = Join-Path (Split-Path $git.Source -Parent) '..\usr\bin\file.exe'
    if (Test-Path -LiteralPath $gitFile) {
        $env:YAZI_FILE_ONE = (Resolve-Path -LiteralPath $gitFile).Path
    }
}
Remove-Variable git -ErrorAction SilentlyContinue

# -------------------------------
# PSReadLine / Completion
# -------------------------------

# 非対話のホスト（リダイレクト中など）では PSReadLine の設定が例外になるため、
# 対話コンソールのときだけ設定する。
$isInteractiveConsole = [Environment]::UserInteractive -and
    $Host.Name -eq 'ConsoleHost' -and
    -not [Console]::IsInputRedirected -and
    -not [Console]::IsOutputRedirected

if ($isInteractiveConsole -and (Get-Command Set-PSReadLineOption -ErrorAction SilentlyContinue)) {
    Import-Module PSReadLine -ErrorAction SilentlyContinue
    $setPsReadLineOption = Get-Command Set-PSReadLineOption -ErrorAction SilentlyContinue
    $setPsReadLineKeyHandler = Get-Command Set-PSReadLineKeyHandler -ErrorAction SilentlyContinue
    $validPsReadLineFunctions = @(
        $setPsReadLineKeyHandler.Parameters['Function'].Attributes |
            Where-Object { $_ -is [System.Management.Automation.ValidateSetAttribute] } |
            ForEach-Object { $_.ValidValues }
    )

    # PSReadLine のバージョンによって無い関数は、エラーにせず無視する。
    # Vi モードでは挿入モードとコマンドモードで別々に割り当てる必要がある。
    function Set-PSReadLineKeyHandlerSafe {
        param(
            [string] $Key,
            [string] $Function,
            [string[]] $ViMode = @('Insert', 'Command')
        )

        if ($validPsReadLineFunctions -contains $Function) {
            foreach ($mode in $ViMode) {
                Set-PSReadLineKeyHandler -Key $Key -Function $Function -ViMode $mode
            }
        }
    }

    # zsh の vi-mode と同じく、コマンドラインを vi キーで編集する。
    Set-PSReadLineOption -EditMode Vi
    Set-PSReadLineOption -HistorySearchCursorMovesToEnd

    Set-PSReadLineOption -Colors @{
        InlinePrediction = "`e[38;5;244m"
        ListPrediction = "`e[38;5;39m"
    }

    # Tab 補完は挿入モードだけ。MenuComplete は補完メニューと ListView の予測表示が同じ領域を
    # 再描画してちらつくため、メニューを出さずに候補を順に挿入する方式にする。
    # ↑↓は入力済みの文字列に前方一致する履歴だけを辿る（zsh の history-prefix-up/down 相当）。
    Set-PSReadLineKeyHandlerSafe -Key Tab -Function TabCompleteNext -ViMode Insert
    Set-PSReadLineKeyHandlerSafe -Key Shift+Tab -Function TabCompletePrevious -ViMode Insert
    Set-PSReadLineKeyHandlerSafe -Key UpArrow -Function HistorySearchBackward
    Set-PSReadLineKeyHandlerSafe -Key DownArrow -Function HistorySearchForward

    if ($setPsReadLineOption.Parameters.ContainsKey('PredictionSource')) {
        try {
            Set-PSReadLineOption -PredictionSource HistoryAndPlugin -ErrorAction Stop
        } catch {
            Set-PSReadLineOption -PredictionSource History -ErrorAction SilentlyContinue
        }
    }

    if ($setPsReadLineOption.Parameters.ContainsKey('PredictionViewStyle')) {
        Set-PSReadLineOption -PredictionViewStyle ListView -ErrorAction SilentlyContinue
    }

    # CompletionPredictor は初回プロンプト時に読み込む (末尾参照)。
    $global:__completionPredictorWanted = $true

    $psfAvailable = $false
    foreach ($modulePath in ($env:PSModulePath -split ';')) {
        if (Test-Path -LiteralPath (Join-Path $modulePath 'PSFzf')) { $psfAvailable = $true; break }
    }
    if ((Get-Command fzf -ErrorAction SilentlyContinue) -and $psfAvailable) {
        # PSFzf は初回キー使用時に読み込む (起動時間短縮)。読み込み後は PSFzf 自身のハンドラに置き換わる。
        function __InvokePSFzfLazy {
            param([string]$Function)
            Import-Module PSFzf -ErrorAction SilentlyContinue
            if (Get-Command Set-PsFzfOption -ErrorAction SilentlyContinue) {
                Set-PsFzfOption `
                    -PSReadlineChordProvider 'Ctrl+t' `
                    -PSReadlineChordReverseHistory 'Ctrl+r' `
                    -PSReadlineChordSetLocation 'Alt+c'
            }
            & $Function
        }
        Set-PSReadLineKeyHandler -Key 'Ctrl+t' -ScriptBlock { __InvokePSFzfLazy -Function 'Invoke-FzfPsReadlineHandlerProvider' }
        Set-PSReadLineKeyHandler -Key 'Ctrl+r' -ScriptBlock { __InvokePSFzfLazy -Function 'Invoke-FzfPsReadlineHandlerHistory' }
        Set-PSReadLineKeyHandler -Key 'Alt+c' -ScriptBlock { __InvokePSFzfLazy -Function 'Invoke-FzfPsReadlineHandlerSetLocation' }
    }
    Remove-Variable psfAvailable -ErrorAction SilentlyContinue
}

# 仕事用プロファイル。共通設定の後に読むので、ここで上書きできる。
$workProfile = Join-Path $PSScriptRoot 'profile.work.ps1'
if (Test-Path -LiteralPath $workProfile) { . $workProfile }
Remove-Variable workProfile -ErrorAction SilentlyContinue

# プロンプトは最後に差し替える。他の初期化がプロンプトを上書きしても starship を優先する。
# init は2段階構成で、短いスタブが --print-full-init を呼ぶ。キャッシュするのは完全版の出力で、
# バイナリの更新時刻をキーにして更新時のみ作り直す。
$starshipCmd = Get-Command starship -ErrorAction SilentlyContinue
if ($starshipCmd) {
    $starshipCacheDir = Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'PowerShell\init-cache'
    $starshipCache = Join-Path $starshipCacheDir ("starship-full-" + (Get-Item -LiteralPath $starshipCmd.Source).LastWriteTimeUtc.Ticks + '.ps1')
    if (-not (Test-Path -LiteralPath $starshipCache)) {
        New-Item -ItemType Directory -Path $starshipCacheDir -Force | Out-Null
        $starshipCacheTmp = "$starshipCache.tmp$PID"
        (& starship init powershell --print-full-init) | Out-File -LiteralPath $starshipCacheTmp -Encoding utf8
        try {
            Move-Item -LiteralPath $starshipCacheTmp -Destination $starshipCache -Force -ErrorAction Stop
        } catch {
            if (Test-Path -LiteralPath $starshipCache) { Remove-Item -LiteralPath $starshipCacheTmp -ErrorAction SilentlyContinue }
        }
        Get-ChildItem -LiteralPath $starshipCacheDir -File -ErrorAction SilentlyContinue |
            Where-Object { $_.Name -match '^starship-\d+\.ps1$' } |
            Remove-Item -Force -ErrorAction SilentlyContinue
    }
    . $starshipCache
    Remove-Variable starshipCmd, starshipCacheDir, starshipCache, starshipCacheTmp -ErrorAction SilentlyContinue
}

# zoxide は prompt 関数を包んでディレクトリの移動を記録する。starship の prompt に
# 上書きされると記録されなくなるので、必ず starship の後に初期化する。
if (Get-Command zoxide -ErrorAction SilentlyContinue) {
    Invoke-Expression (& { (zoxide init powershell | Out-String) })
}

# >>> intelligent-terminal shell-integration >>>
# Auto-generated by Intelligent Terminal. Do not edit between markers.
# Documents is resolved at runtime so this survives OneDrive Known
# Folder Move and is a silent no-op on machines without IT installed.
$__it_si = Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'PowerShell\shell-integration_v1.ps1'
if (Test-Path -LiteralPath $__it_si) { . $__it_si }
Remove-Variable __it_si -ErrorAction SilentlyContinue
# <<< intelligent-terminal shell-integration <<<

# CompletionPredictor は初回プロンプト時に読み込む (入力予測に必要なため)。
if ($global:__completionPredictorWanted) {
    $global:__promptBeforeLazyCompletionPredictor = $function:prompt
    function prompt {
        if (-not $global:__completionPredictorLoaded) {
            $global:__completionPredictorLoaded = $true
            Import-Module CompletionPredictor -ErrorAction SilentlyContinue
        }
        & $global:__promptBeforeLazyCompletionPredictor
    }
}

# WinGet.CommandNotFound の読み込みだけは、初回プロンプト表示後のアイドル時 (300ms 無入力) に行う。
Register-EngineEvent -SourceIdentifier PowerShell.OnIdle -MaxTriggerCount 1 -SupportEvent -Action {
    $global:__winGetCommandNotFoundLoaded = $true
    Import-Module Microsoft.WinGet.CommandNotFound -ErrorAction SilentlyContinue
} | Out-Null

if ($env:SSH_AUTH_SOCK -like "*wezterm*") {
    Remove-Item Env:SSH_AUTH_SOCK -ErrorAction SilentlyContinue
}
