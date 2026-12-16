# Windows ホスト側のセットアップ。WSL2 (Ubuntu) の中のセットアップは WSL 内で `mise run setup` を実行する (docs/WINDOWS.md)。
# 管理者権限は不要。冪等なので再実行してよい。
#
# 実行例 (PowerShell): powershell -ExecutionPolicy Bypass -File \\wsl.localhost\Ubuntu\home\<user>\src\github.com\kenshin-morioka\dotfiles\windows\setup.ps1
param(
    [string]$Distro = "Ubuntu",
    # WSL 内の dotfiles の場所 ($HOME からの相対パス。ghq の root は ~/src)
    [string]$RepoPath = "src/github.com/kenshin-morioka/dotfiles"
)

$ErrorActionPreference = "Stop"

if (-not (Get-Command winget -ErrorAction SilentlyContinue)) {
    throw "winget が見つかりません。Microsoft Store の「アプリ インストーラー」を更新してください"
}
if (-not (Get-Command wsl -ErrorAction SilentlyContinue)) {
    throw "wsl が見つかりません。管理者 PowerShell で 'wsl --install -d $Distro' を実行して再起動してください"
}

# wsl -l -q は UTF-16 で出力するため、NUL を除いて比較する
$distros = (wsl.exe -l -q) -replace "`0", "" | Where-Object { $_.Trim() -ne "" } | ForEach-Object { $_.Trim() }
if ($distros -notcontains $Distro) {
    throw "WSL ディストリ '$Distro' がありません。'wsl --install -d $Distro' で導入してください (導入済み: $($distros -join ', '))"
}

Write-Host "📦 Windows 側のアプリをインストール中 (windows/winget.json)..."
$wingetFile = Join-Path $PSScriptRoot "winget.json"
winget import -i $wingetFile --accept-package-agreements --accept-source-agreements --disable-interactivity
# 導入済みのパッケージでも winget import は非ゼロで終了しうるため、終了コードではなく実際に導入されているかで成否を判定する
$packageIds = (Get-Content $wingetFile -Raw | ConvertFrom-Json).Sources.Packages.PackageIdentifier
$missing = @($packageIds | Where-Object {
    winget list --id $_ --exact --accept-source-agreements | Out-Null
    $LASTEXITCODE -ne 0
})
if ($missing.Count -gt 0) {
    throw "次のパッケージが導入されていません: $($missing -join ', ')"
}

# WezTerm の設定は WSL 内のリポジトリを直接参照する (シンボリックリンクは管理者権限か開発者モードが必要なため、環境変数で指す)
$wslHome = (wsl.exe -d $Distro -e sh -c 'printf %s "$HOME"').Trim()
$configPath = (wsl.exe -d $Distro -e wslpath -w "$wslHome/$RepoPath/wezterm/wezterm.lua").Trim()
if ($LASTEXITCODE -ne 0 -or -not $wslHome -or -not $configPath) {
    throw "WSL ($Distro) からパスを取得できませんでした。'wsl -d $Distro' で起動できるか確認してください"
}
if (-not (Test-Path $configPath)) {
    Write-Warning "WezTerm の設定が見つかりません: $configPath (WSL 内で dotfiles を clone してから再実行してください)"
}
[Environment]::SetEnvironmentVariable("WEZTERM_CONFIG_FILE", $configPath, "User")
# wezterm.lua が WSL ドメインの起動先に使う
[Environment]::SetEnvironmentVariable("WEZTERM_WSL_DISTRO", $Distro, "User")
Write-Host "✅ WEZTERM_CONFIG_FILE を設定しました: $configPath"
Write-Host "   WezTerm は起動し直すと反映されます"
