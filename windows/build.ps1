# build.ps1 —— Windows 版构建脚本（需在 Windows 10/11 x64 上运行；本仓库作者未在 Windows 上验证）
# 用法：
#   powershell -ExecutionPolicy Bypass -File build.ps1              # 依赖框架的发布（体积小，需 .NET 8 Desktop Runtime）
#   powershell -ExecutionPolicy Bypass -File build.ps1 -SelfContained  # 自包含发布（无需预装 .NET）
#   powershell -ExecutionPolicy Bypass -File build.ps1 -Installer      # 额外尝试用 Inno Setup 6 打安装包
param(
    [switch]$SelfContained,
    [switch]$Installer
)

$ErrorActionPreference = "Stop"
$Root = Split-Path -Parent $MyInvocation.MyCommand.Path
$Proj = Join-Path $Root "BanlanceWin\BanlanceWin.csproj"
$Out = Join-Path $Root "dist\win-x64"
$Version = "1.0.0"

Write-Host "==> 检查 .NET SDK" -ForegroundColor Cyan
if (-not (Get-Command dotnet -ErrorAction SilentlyContinue)) {
    throw "未找到 dotnet。请安装 .NET 8 SDK：https://dotnet.microsoft.com/download/dotnet/8.0"
}
dotnet --info | Select-Object -First 12

Write-Host "==> 发布 BanlanceWin $Version" -ForegroundColor Cyan
$args = @("publish", $Proj, "-c", "Release", "-r", "win-x64", "-o", $Out, "--nologo")
if ($SelfContained) {
    $args += @("--self-contained", "true", "-p:PublishSingleFile=true", "-p:IncludeNativeLibrariesForSelfExtract=true")
} else {
    $args += @("--self-contained", "false")
}
& dotnet @args
if ($LASTEXITCODE -ne 0) { throw "dotnet publish 失败（退出码 $LASTEXITCODE）" }

$Exe = Join-Path $Out "BanlanceWin.exe"
if (-not (Test-Path $Exe)) { throw "未找到产物 $Exe" }
Write-Host "已生成：$Exe" -ForegroundColor Green

# ZIP 压缩包
$Zip = Join-Path $Root "dist\BanlanceWin-$Version-win-x64.zip"
if (Test-Path $Zip) { Remove-Item $Zip -Force }
Compress-Archive -Path (Join-Path $Out "*") -DestinationPath $Zip
Write-Host "已生成：$Zip" -ForegroundColor Green

if ($Installer) {
    Write-Host "==> 使用 Inno Setup 打包安装程序" -ForegroundColor Cyan
    $Iscc = $null
    $cmd = Get-Command ISCC.exe -ErrorAction SilentlyContinue
    if ($cmd) { $Iscc = $cmd.Source }
    if (-not $Iscc) {
        $candidates = @(
            "${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe",
            "$env:ProgramFiles\Inno Setup 6\ISCC.exe"
        )
        foreach ($c in $candidates) { if (Test-Path $c) { $Iscc = $c; break } }
    }
    if (-not $Iscc) {
        Write-Warning "未找到 Inno Setup 6（ISCC.exe）。请安装后重试，或手动用 installer\BanlanceWin.iss 编译。"
    } else {
        $Iss = Join-Path $Root "installer\BanlanceWin.iss"
        & $Iscc "/DAppVersion=$Version" "/DSourceDir=$Out" "/O$Root\dist" $Iss
        if ($LASTEXITCODE -ne 0) { throw "ISCC 编译失败（退出码 $LASTEXITCODE）" }
        Write-Host "已生成安装包：$(Join-Path $Root "dist\BanlanceSetup-$Version.exe")" -ForegroundColor Green
    }
}

Write-Host ""
Write-Host "完成。产物目录：$(Join-Path $Root 'dist')" -ForegroundColor Green
Write-Host "提示：未签名的 exe 首次运行会触发 SmartScreen「Windows 已保护你的电脑」→ 更多信息 → 仍要运行。" -ForegroundColor Yellow
Write-Host "正式分发前请使用代码签名证书签名（见 windows/README.md）。" -ForegroundColor Yellow
