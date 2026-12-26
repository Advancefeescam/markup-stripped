param(
    [Parameter(Mandatory = $true)]
    [string]$InputApk,
    [string]$KeystorePath = "$env:USERPROFILE\.markup-local\markup-personal.jks",
    [string]$KeyAlias = "markup-release",
    [string]$KeystorePass = $env:MARKUP_KS_PASS,
    [string]$OutputApk = "$PSScriptRoot\..\Markup-stripped-arm64.apk"
)

$ErrorActionPreference = "Stop"

$repoRoot = (Resolve-Path "$PSScriptRoot\..").Path
$workDecoded = Join-Path $repoRoot "decoded"
$unsignedApk = Join-Path $repoRoot "markup-unsigned.apk"
$alignedApk = Join-Path $repoRoot "markup-aligned.apk"
$manifestPatch = Join-Path $repoRoot "patches\AndroidManifest.xml"
$toolsDir = Join-Path $repoRoot "tools"

# Locate Android SDK build-tools
$sdkRoot = if ($env:ANDROID_HOME) { $env:ANDROID_HOME } else { "$env:LOCALAPPDATA\Android\Sdk" }
$btDir = Get-ChildItem "$sdkRoot\build-tools" -Directory | Sort-Object Name -Descending | Select-Object -First 1
if (-not $btDir) { throw "Android SDK build-tools not found under $sdkRoot\build-tools" }
$bt = $btDir.FullName

# Locate or download apktool
New-Item -ItemType Directory -Force -Path $toolsDir | Out-Null
$apktoolJar = Get-ChildItem "$toolsDir\*.jar" -ErrorAction SilentlyContinue | Select-Object -First 1
if (-not $apktoolJar) {
    gh release download --repo iBotPeaches/Apktool --pattern "*.jar" --dir $toolsDir --clobber
    $apktoolJar = Get-ChildItem "$toolsDir\*.jar" | Select-Object -First 1
}

if (-not (Test-Path $KeystorePath)) {
    throw "Keystore not found at $KeystorePath. Generate one with keytool before running."
}
if (-not $KeystorePass) {
    $sec = Read-Host "Keystore password" -AsSecureString
    $KeystorePass = [Runtime.InteropServices.Marshal]::PtrToStringAuto(
        [Runtime.InteropServices.Marshal]::SecureStringToBSTR($sec)
    )
}

Write-Host "==> Decoding $InputApk..."
java -jar $apktoolJar.FullName d -f -o $workDecoded $InputApk
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

Write-Host "==> Applying stripped AndroidManifest.xml..."
Copy-Item -Force $manifestPatch (Join-Path $workDecoded "AndroidManifest.xml")

Write-Host "==> Rebuilding APK..."
java -jar $apktoolJar.FullName b -o $unsignedApk $workDecoded
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

Write-Host "==> Zipaligning..."
& "$bt\zipalign.exe" -p -f 4 $unsignedApk $alignedApk
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

Write-Host "==> Signing with $KeystorePath ($KeyAlias)..."
& "$bt\apksigner.bat" sign --ks $KeystorePath --ks-key-alias $KeyAlias --ks-pass "pass:$KeystorePass" --key-pass "pass:$KeystorePass" --out $OutputApk $alignedApk
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

Write-Host "==> Verifying signature & permissions..."
& "$bt\apksigner.bat" verify --verbose $OutputApk
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
& "$bt\aapt2.exe" dump permissions $OutputApk

Write-Host "`nDone: $OutputApk"
