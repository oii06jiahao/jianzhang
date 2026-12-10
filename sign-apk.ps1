param(
    [string]$Sdk = $env:ANDROID_HOME,
    [string]$BuildTools = '36.0.0',
    [Parameter(Mandatory = $true)][string]$InputApk,
    [Parameter(Mandatory = $true)][string]$OutputApk
)

$ErrorActionPreference = 'Stop'
if (!$Sdk) { $Sdk = $env:ANDROID_SDK_ROOT }
if (!$Sdk) { $Sdk = Join-Path $env:LOCALAPPDATA 'Android\Sdk' }
$tools = Join-Path $Sdk "build-tools\$BuildTools"
$root = $PSScriptRoot
$build = Join-Path $root 'build'
$signing = Join-Path $root '.signing'
$key = Join-Path $signing 'local.p12'
$aligned = Join-Path $build 'pilot-aligned.apk'
$apk = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutputApk)

function Invoke-BuildTool($Executable, [string[]]$Arguments) {
    & $Executable @Arguments
    if ($LASTEXITCODE -ne 0) { throw "Build tool failed ($LASTEXITCODE) - $Executable" }
}

New-Item -ItemType Directory -Force -Path $build, $signing | Out-Null
if (!(Test-Path -LiteralPath $key)) {
    throw 'Signing key .signing/local.p12 is required for upgrade installs.'
}
$unsigned = (Resolve-Path -LiteralPath $InputApk).Path
$prompted = -not $env:JIANZHANG_KEYSTORE_PASSWORD
if ($prompted) {
    $password = Read-Host 'Android signing keystore password' -AsSecureString
    $env:JIANZHANG_KEYSTORE_PASSWORD = [System.Net.NetworkCredential]::new('', $password).Password
    $password.Dispose()
}
$keyPassword = if ($env:JIANZHANG_KEY_PASSWORD) {
    'env:JIANZHANG_KEY_PASSWORD'
} else {
    'env:JIANZHANG_KEYSTORE_PASSWORD'
}

try {
    Invoke-BuildTool (Join-Path $tools 'zipalign.exe') @('-f', '-P', '16', '4', $unsigned, $aligned)
    Invoke-BuildTool (Join-Path $tools 'apksigner.bat') @('sign', '--ks', $key, '--ks-key-alias',
        'jianzhang-local', '--ks-pass', 'env:JIANZHANG_KEYSTORE_PASSWORD', '--key-pass', $keyPassword,
        '--out', $apk, $aligned)
    Invoke-BuildTool (Join-Path $tools 'apksigner.bat') @('verify', '--verbose', $apk)
    Get-Item -LiteralPath $apk
} finally {
    if ($prompted) { Remove-Item Env:JIANZHANG_KEYSTORE_PASSWORD -ErrorAction SilentlyContinue }
}
