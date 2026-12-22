<#
Prepara i file da pubblicare (Android e Windows) in app/build/pubblicazione.
Compila solo in release, con codice offuscato e ridotto, e si ferma se trova
qualcosa di debug o di prova. Non pubblica niente.

  pwsh app/tool/release.ps1
  pwsh app/tool/release.ps1 -CheckApk file.apk    # controlla solo un APK

Se GOOGLE_CLIENT_ID e GOOGLE_CLIENT_SECRET sono nell'ambiente, la build ha il
backup su Google Drive. Nessun'altra opzione di compilazione viene passata.
#>
param([string]$CheckApk)
$ErrorActionPreference = 'Stop'
$app = Split-Path $PSScriptRoot
Set-Location $app

function Invoke-Step([string]$Name, [scriptblock]$Command) {
    Write-Host "== $Name"
    & $Command
    if ($LASTEXITCODE -ne 0) { throw "$Name non riuscito." }
}

function Assert-That([bool]$Ok, [string]$Problem) {
    if (-not $Ok) { throw "NON pubblicare: $Problem" }
}

$version = [regex]::Match((Get-Content pubspec.yaml -Raw), '(?m)^version: ([\d.]+)\+').Groups[1].Value

function Test-Apk([string]$Apk) {
    $sdk = if ($env:ANDROID_HOME) { $env:ANDROID_HOME } else { "$env:LOCALAPPDATA\Android\Sdk" }
    $tools = Get-ChildItem "$sdk\build-tools" | Sort-Object { [version]($_.Name -replace '-.*') } | Select-Object -Last 1
    if (-not $env:JAVA_HOME) {
        $java = [regex]::Match((flutter doctor -v | Out-String), 'Java binary at: (.+)').Groups[1].Value.Trim()
        $env:JAVA_HOME = Split-Path (Split-Path $java)
    }
    $info = & "$($tools.FullName)\aapt.exe" dump badging $Apk | Out-String
    Assert-That ($info -match "package: name='app.vista.vista' .*versionName='$([regex]::Escape($version))'") "nome o versione dell'APK sbagliati."
    Assert-That ($info -notmatch 'application-debuggable') "l'APK e' di debug."
    Assert-That ($info -match "native-code: 'arm64-v8a' 'armeabi-v7a'\s") "l'APK deve avere solo le librerie ARM."
    $signer = & "$($tools.FullName)\apksigner.bat" verify --print-certs $Apk | Out-String
    Assert-That ($LASTEXITCODE -eq 0 -and $signer -match 'certificate DN') "la firma dell'APK non e' valida."
    Assert-That ($signer -notmatch 'CN=Android Debug') "l'APK e' firmato con la chiave di debug (manca android/key.properties)."
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $zip = [IO.Compression.ZipFile]::OpenRead($Apk)
    try { $names = $zip.Entries.FullName } finally { $zip.Dispose() }
    $extra = $names -match 'kernel_blob|DebugProbes|tooling-metadata|VkLayer'
    Assert-That (-not $extra) "nell'APK ci sono file di debug: $extra"
}

if ($CheckApk) {
    Test-Apk (Resolve-Path $CheckApk).Path
    Write-Host 'APK a posto.'
    exit 0
}

Assert-That (-not (git status --porcelain --untracked-files=no)) 'ci sono modifiche non salvate in un commit.'
Invoke-Step 'Analisi' { flutter analyze }
Invoke-Step 'Test app' { flutter test }
Push-Location ../vista_resolver
Invoke-Step 'Test risolutore' { dart test }
Pop-Location

$out = "$app\build\pubblicazione"
$win = "$app\build\windows\x64\runner\Release"
# Niente avanzi di build precedenti nei file da pubblicare.
foreach ($d in $out, $win) { if (Test-Path $d) { Remove-Item $d -Recurse -Force } }
New-Item -ItemType Directory $out | Out-Null

$options = @('--release', '--obfuscate')
if ($env:GOOGLE_CLIENT_ID -and $env:GOOGLE_CLIENT_SECRET) {
    $options += "--dart-define=GOOGLE_CLIENT_ID=$env:GOOGLE_CLIENT_ID", "--dart-define=GOOGLE_CLIENT_SECRET=$env:GOOGLE_CLIENT_SECRET"
}
Invoke-Step 'Android' { flutter build apk @options "--split-debug-info=$out\simboli\android" }
Invoke-Step 'Windows' { flutter build windows @options "--split-debug-info=$out\simboli\windows" }

$apk = "$out\Vista-$version-android.apk"
Copy-Item build\app\outputs\flutter-apk\app-release.apk $apk
Test-Apk $apk
Assert-That (Test-Path "$win\data\app.so") 'la build Windows non e'' in release.'
$extra = Get-ChildItem $win -Recurse -Include *.pdb, *.lib, *.exp, kernel_blob.bin
Assert-That (-not $extra) "nella build Windows ci sono file di debug: $extra"
Compress-Archive "$win\*" "$out\Vista-$version-windows-x64.zip"

Get-ChildItem $out -File | ForEach-Object {
    '{0}  {1:n1} MB  SHA-256 {2}' -f $_.Name, ($_.Length / 1MB), (Get-FileHash $_.FullName).Hash
}
Write-Host "Pronti in $out. I simboli servono a leggere gli errori: conservali, non pubblicarli."
