param([Parameter(Mandatory=$true)][string]$SdkRoot,[Parameter(Mandatory=$true)][string]$JdkPath)
$ErrorActionPreference='Stop'
$appRoot=$PSScriptRoot
$projectRoot=Split-Path $appRoot -Parent
$buildRoot=Join-Path $appRoot 'build-natural35-v32'
$classRoot=Join-Path $buildRoot 'classes'
$distRoot=Join-Path $appRoot 'dist'
$env:JAVA_HOME=$JdkPath
$env:PATH=(Join-Path $JdkPath 'bin')+';'+$env:PATH
$androidJar=Join-Path $SdkRoot 'platforms/android-35/android.jar'
$tools=Join-Path $SdkRoot 'build-tools/35.0.0'
foreach($check in @($androidJar,(Join-Path $JdkPath 'bin/javac.exe'),(Join-Path $tools 'aapt.exe'))){if(-not(Test-Path -LiteralPath $check)){throw "Missing build dependency: $check"}}
New-Item -ItemType Directory -Path $classRoot,$distRoot -Force | Out-Null
$frozenInputs=@{}
$inputFiles=@((Get-Item -LiteralPath (Join-Path $appRoot 'AndroidManifest.xml')),(Get-Item -LiteralPath $PSCommandPath))+
 @(Get-ChildItem (Join-Path $appRoot 'src') -File -Recurse)+@(Get-ChildItem (Join-Path $projectRoot 'web') -File -Recurse)
foreach($inputFile in $inputFiles){$rel=$inputFile.FullName.Substring($projectRoot.Length+1).Replace('\','/');$frozenInputs[$rel]=(Get-FileHash -Algorithm SHA256 -LiteralPath $inputFile.FullName).Hash.ToLowerInvariant()}
$resolvedClassRoot=(Resolve-Path -LiteralPath $classRoot).Path
foreach($oldClass in @(Get-ChildItem -LiteralPath $classRoot -Filter '*.class' -File -Recurse)){
 $resolvedClass=(Resolve-Path -LiteralPath $oldClass.FullName).Path
 if(-not $resolvedClass.StartsWith($resolvedClassRoot+[IO.Path]::DirectorySeparatorChar,[StringComparison]::OrdinalIgnoreCase)){throw 'Class cleanup escaped expected build directory'}
 Remove-Item -LiteralPath $resolvedClass -ErrorAction Stop
}
$javaSources=@(Get-ChildItem (Join-Path $appRoot 'src') -Filter '*.java' -File -Recurse | ForEach-Object FullName)
& (Join-Path $JdkPath 'bin/javac.exe') -encoding UTF-8 -source 8 -target 8 -classpath $androidJar -d $classRoot @javaSources
if($LASTEXITCODE -ne 0){throw 'Java compilation failed'}
$classFiles=@(Get-ChildItem -LiteralPath $classRoot -Filter '*.class' -File -Recurse | ForEach-Object FullName)
& (Join-Path $tools 'd8.bat') --lib $androidJar --min-api 26 --output $buildRoot @classFiles
if($LASTEXITCODE -ne 0){throw 'DEX conversion failed'}
$assetRoot=Join-Path $buildRoot 'assets'
New-Item -ItemType Directory -Path $assetRoot -Force | Out-Null
Copy-Item -Path (Join-Path $projectRoot 'web/*') -Destination $assetRoot -Recurse -Force
Copy-Item -LiteralPath (Join-Path $projectRoot 'web/natural35.html') -Destination (Join-Path $assetRoot 'matrix32.html') -Force
$unsigned=Join-Path $buildRoot 'unsigned.apk'
& (Join-Path $tools 'aapt.exe') package -f -M (Join-Path $appRoot 'AndroidManifest.xml') -I $androidJar -A $assetRoot -F $unsigned
if($LASTEXITCODE -ne 0){throw 'APK resources packaging failed'}
Push-Location $buildRoot
try{& (Join-Path $tools 'aapt.exe') add $unsigned classes.dex;if($LASTEXITCODE -ne 0){throw 'Adding DEX failed'}}finally{Pop-Location}
$aligned=Join-Path $buildRoot 'aligned.apk'
& (Join-Path $tools 'zipalign.exe') -f 4 $unsigned $aligned
if($LASTEXITCODE -ne 0){throw 'APK alignment failed'}
$key=Join-Path $appRoot 'debug.keystore'
if(-not(Test-Path -LiteralPath $key)){
 & (Join-Path $JdkPath 'bin/keytool.exe') -genkeypair -keystore $key -storepass android -alias androiddebugkey -keypass android -dname 'CN=Android Debug,O=Android,C=US' -validity 10000 -keyalg RSA -keysize 2048
 if($LASTEXITCODE -ne 0){throw 'Debug signing key generation failed'}
}
$apk=Join-Path $distRoot 'natural35-v32-debug.apk'
& (Join-Path $tools 'apksigner.bat') sign --ks $key --ks-pass pass:android --key-pass pass:android --out $apk $aligned
if($LASTEXITCODE -ne 0){throw 'APK signing failed'}
$signatureReport=@(& (Join-Path $tools 'apksigner.bat') verify --verbose $apk 2>&1)
if($LASTEXITCODE -ne 0){throw 'APK signature verification failed'}
Write-Output $signatureReport
foreach($rel in $frozenInputs.Keys){if((Get-FileHash -Algorithm SHA256 -LiteralPath (Join-Path $projectRoot $rel)).Hash.ToLowerInvariant() -ne $frozenInputs[$rel]){throw "Input changed during APK build: $rel"}}
$apkRecord=[ordered]@{passed=$true;hardware_tested=$false;min_sdk=26;target_sdk=35;apk='android/dist/natural35-v32-debug.apk';apk_sha256=(Get-FileHash -Algorithm SHA256 -LiteralPath $apk).Hash.ToLowerInvariant();source_sha256=$frozenInputs;signature_report=($signatureReport -join "`n")}
$apkRecord | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath (Join-Path $distRoot 'natural35-build-manifest.json') -Encoding UTF8
Write-Output "Verified debug APK: $apk"
Get-FileHash -Algorithm SHA256 -LiteralPath $apk
