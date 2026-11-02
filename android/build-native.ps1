param(
 [string]$KeyStore=(Join-Path $PSScriptRoot 'debug.keystore'),
 [string]$SdkRoot=(Join-Path $PSScriptRoot '../../tmp/android-tools/sdk'),
 [string]$JdkPath=(Join-Path $PSScriptRoot '../../tmp/android-tools/jdk/jdk-21.0.12.1+1')
)
$ErrorActionPreference='Stop'
$appRoot=$PSScriptRoot
$buildRoot=Join-Path $appRoot 'build-native'
$distRoot=Join-Path $appRoot 'dist'
$classRoot=Join-Path $buildRoot 'classes'
$env:JAVA_HOME=(Resolve-Path -LiteralPath $JdkPath).Path
$env:PATH=(Join-Path $env:JAVA_HOME 'bin')+';'+$env:PATH
$androidJar=Join-Path $SdkRoot 'platforms/android-35/android.jar'
$tools=Join-Path $SdkRoot 'build-tools/35.0.0'
New-Item -ItemType Directory -Path $classRoot,$distRoot -Force | Out-Null
$frozenInputs=@{}
$inputs=@(Get-Item (Join-Path $appRoot 'AndroidManifest.xml'))+@(Get-Item $PSCommandPath)+@(Get-ChildItem (Join-Path $appRoot 'src') -File -Recurse)+@(Get-ChildItem (Join-Path $appRoot 'res') -File -Recurse)+@(Get-ChildItem (Join-Path $appRoot 'assets') -File -Recurse)
foreach($inputFile in $inputs){$relative=$inputFile.FullName.Substring($appRoot.Length+1).Replace('\','/');$frozenInputs[$relative]=(Get-FileHash -Algorithm SHA256 -LiteralPath $inputFile.FullName).Hash.ToLowerInvariant()}
$resolvedRoot=(Resolve-Path -LiteralPath $classRoot).Path
foreach($old in @(Get-ChildItem -LiteralPath $classRoot -Filter '*.class' -File -Recurse)){
 $resolved=(Resolve-Path -LiteralPath $old.FullName).Path
 if(-not $resolved.StartsWith($resolvedRoot+[IO.Path]::DirectorySeparatorChar,[StringComparison]::OrdinalIgnoreCase)){throw 'Unexpected class cleanup path'}
 Remove-Item -LiteralPath $resolved
}
$sources=@(Get-ChildItem (Join-Path $appRoot 'src') -Filter '*.java' -Recurse -File | ForEach-Object FullName)
& (Join-Path $env:JAVA_HOME 'bin/javac.exe') -encoding UTF-8 -source 8 -target 8 -classpath $androidJar -d $classRoot @sources
if($LASTEXITCODE -ne 0){throw 'Native Java compilation failed'}
$classJar=Join-Path $buildRoot 'classes.jar'
& (Join-Path $env:JAVA_HOME 'bin/jar.exe') --create --file $classJar -C $classRoot .
if($LASTEXITCODE -ne 0){throw 'Class archive failed'}
& (Join-Path $tools 'd8.bat') --lib $androidJar --min-api 26 --output $buildRoot $classJar
if($LASTEXITCODE -ne 0){throw 'DEX conversion failed'}
$unsigned=Join-Path $buildRoot 'unsigned.apk'
& (Join-Path $tools 'aapt.exe') package -f -M (Join-Path $appRoot 'AndroidManifest.xml') -S (Join-Path $appRoot 'res') -A (Join-Path $appRoot 'assets') -I $androidJar -F $unsigned
if($LASTEXITCODE -ne 0){throw 'Native resources packaging failed'}
Push-Location $buildRoot
try{& (Join-Path $tools 'aapt.exe') add $unsigned classes.dex;if($LASTEXITCODE -ne 0){throw 'DEX packaging failed'}}finally{Pop-Location}
$aligned=Join-Path $buildRoot 'aligned.apk'
& (Join-Path $tools 'zipalign.exe') -f 4 $unsigned $aligned
if($LASTEXITCODE -ne 0){throw 'Alignment failed'}
$apk=Join-Path $distRoot 'xianyu-native-v1.12.apk'
& (Join-Path $tools 'apksigner.bat') sign --ks $KeyStore --ks-pass pass:android --key-pass pass:android --out $apk $aligned
if($LASTEXITCODE -ne 0){throw 'Signing failed'}
$verification=@(& (Join-Path $tools 'apksigner.bat') verify --verbose $apk 2>&1)
if($LASTEXITCODE -ne 0){throw 'Signature verification failed'}
foreach($relative in $frozenInputs.Keys){if((Get-FileHash -Algorithm SHA256 -LiteralPath (Join-Path $appRoot $relative)).Hash.ToLowerInvariant() -ne $frozenInputs[$relative]){throw "Input changed: $relative"}}
[ordered]@{passed=$true;hardware_tested=$false;min_sdk=26;target_sdk=35;apk='xianyu-native-v1.12.apk';apk_sha256=(Get-FileHash -Algorithm SHA256 -LiteralPath $apk).Hash.ToLowerInvariant();source_sha256=$frozenInputs;signature_report=($verification -join "`n")} | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath (Join-Path $distRoot 'xianyu-native-build.json') -Encoding UTF8
Write-Output $verification
Write-Output "Verified native APK: $apk"
