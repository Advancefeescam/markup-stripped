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
$auditScript = Join-Path $repoRoot "scripts\audit_apk.py"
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

Write-Host "==> Decoding $InputApk (DEX untouched with -s)..."
java -jar $apktoolJar.FullName d -s -f -o $workDecoded $InputApk
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

Write-Host "==> Applying stripped AndroidManifest.xml..."
Copy-Item -Force $manifestPatch (Join-Path $workDecoded "AndroidManifest.xml")

# Remove non-arm64 ABIs if present
foreach ($abi in @("armeabi-v7a", "armeabi", "x86", "x86_64")) {
    $abiPath = Join-Path $workDecoded "lib\$abi"
    if (Test-Path $abiPath) {
        Write-Host "==> Removing lib/$abi..."
        Remove-Item -Recurse -Force $abiPath
    }
}

Write-Host "==> Rebuilding APK..."
java -jar $apktoolJar.FullName b -o $unsignedApk $workDecoded
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

Write-Host "==> Zipaligning (16 KB page-aligned when supported)..."
$zipHelp = (& "$bt\zipalign.exe" --help 2>&1) -join "`n"
if ($zipHelp -match "-P") {
    & "$bt\zipalign.exe" -P 16 -f 4 $unsignedApk $alignedApk
} else {
    & "$bt\zipalign.exe" -p -f 4 $unsignedApk $alignedApk
}
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

Write-Host "==> Signing with $KeystorePath ($KeyAlias)..."
& "$bt\apksigner.bat" sign --ks $KeystorePath --ks-key-alias $KeyAlias --ks-pass "pass:$KeystorePass" --key-pass "pass:$KeystorePass" --out $OutputApk $alignedApk
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

Write-Host "==> Verifying signature, privacy audit & permissions..."
& "$bt\apksigner.bat" verify --verbose $OutputApk
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
if ((Get-Command python -ErrorAction SilentlyContinue) -and (Test-Path $auditScript)) {
    python $auditScript $workDecoded $OutputApk
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
}
& "$bt\aapt2.exe" dump permissions $OutputApk

Write-Host "`nDone: $OutputApk"
