# 构建可安装的 release APK（arm64 单 ABI，体积约 16MB）
#
# 用法（Windows 自带 PowerShell 即可）：
#   powershell -NoProfile -ExecutionPolicy Bypass -File tool\build_release.ps1
#
# 为什么不用默认的 `flutter build apk --release`：
#   默认会把 arm64-v8a / armeabi-v7a / x86_64 三套引擎都打进去，
#   APK 从 16MB 涨到 49MB，而手机只会用到其中一套。
#
# 发版时记得同步改版本号的两处：
#   lib\models.dart  -> const String kAppVersion = 'x.y.z';
#   pubspec.yaml     -> version: x.y.z+n

$ErrorActionPreference = 'Stop'
Set-Location (Split-Path $PSScriptRoot -Parent)

flutter build apk --release --target-platform android-arm64 --obfuscate --split-debug-info=build\symbols
if ($LASTEXITCODE -ne 0) { throw 'flutter build failed' }

$apk = 'build\app\outputs\flutter-apk\app-release.apk'
$size = [math]::Round((Get-Item $apk).Length / 1MB, 2)
Write-Host "APK: $apk ($size MB)" -ForegroundColor Green

$line = Select-String -Path lib\models.dart -Pattern "kAppVersion = '([^']+)'" | Select-Object -First 1
$version = $line.Matches[0].Groups[1].Value
Write-Host "version: $version"

New-Item -ItemType Directory -Force dist | Out-Null
New-Item -ItemType Directory -Force "dist\symbols-$version" | Out-Null
Copy-Item $apk "dist\budget_guard-$version-arm64.apk" -Force
Copy-Item build\symbols\* "dist\symbols-$version\" -Force
Write-Host "archived to dist\budget_guard-$version-arm64.apk" -ForegroundColor Green
