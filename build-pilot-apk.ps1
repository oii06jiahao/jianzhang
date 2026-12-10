param(
    [string]$Flutter = 'flutter',
    [string]$Sdk = $env:ANDROID_HOME
)

$ErrorActionPreference = 'Stop'
if (!$Sdk) { $Sdk = $env:ANDROID_SDK_ROOT }
if (!$Sdk) { $Sdk = Join-Path $env:LOCALAPPDATA 'Android\Sdk' }
$flutterCommand = (Get-Command $Flutter -ErrorAction Stop).Source
$previousSdk = $env:ANDROID_HOME
$env:ANDROID_HOME = $Sdk
Push-Location (Join-Path $PSScriptRoot 'pilot')
try {
    & $flutterCommand build apk --release --target-platform android-arm64
    if ($LASTEXITCODE -ne 0) { throw "Flutter APK build failed ($LASTEXITCODE)" }
    $flutterOutput = Join-Path $PWD 'build\app\outputs\flutter-apk\app-release.apk'
    & (Join-Path $PSScriptRoot 'sign-apk.ps1') -Sdk $Sdk -InputApk $flutterOutput -OutputApk (Join-Path $PSScriptRoot 'build\Jianzhang-pilot.apk')
} finally {
    Pop-Location
    $env:ANDROID_HOME = $previousSdk
}
