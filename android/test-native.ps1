param([switch]$RunOnEmulator)
$ErrorActionPreference='Stop'
$sdk=(Resolve-Path (Join-Path $PSScriptRoot '../../tmp/android-tools/sdk')).Path
$jdk=(Resolve-Path (Join-Path $PSScriptRoot '../../tmp/android-tools/jdk/jdk-21.0.12.1+1')).Path
$env:JAVA_HOME=$jdk
$env:PATH=(Join-Path $jdk 'bin')+';'+$env:PATH
$env:ANDROID_USER_HOME=(Resolve-Path (Join-Path $PSScriptRoot '../../tmp/android-tools/user')).Path
$env:ANDROID_SDK_HOME=$env:ANDROID_USER_HOME
$tools=Join-Path $sdk 'build-tools/35.0.0'
$androidJar=Join-Path $sdk 'platforms/android-35/android.jar'
$unitClasses=Join-Path $PSScriptRoot 'build-native/test-classes'
New-Item -ItemType Directory -Path $unitClasses -Force | Out-Null
$unitSources=@('src/com/zitan/fpga/matrix/InstrumentProtocol.java','src/com/zitan/fpga/matrix/KeyMapping.java','tests/KeyMappingTest.java','src/com/zitan/fpga/matrix/EnvelopeGeometry.java','src/com/zitan/fpga/matrix/RhythmEngine.java','src/com/zitan/fpga/matrix/MidiScore.java','src/com/zitan/fpga/matrix/ScorePlayer.java','tests/ProtocolTest.java','tests/EnvelopeGeometryTest.java','tests/RhythmEngineTest.java','tests/MidiScoreTest.java','tests/ScorePlayerTest.java') | ForEach-Object { Join-Path $PSScriptRoot $_ }
& (Join-Path $jdk 'bin/javac.exe') -encoding UTF-8 -d $unitClasses @unitSources
if($LASTEXITCODE -ne 0){throw 'JVM test compilation failed'}
foreach($test in @('KeyMappingTest','ProtocolTest','EnvelopeGeometryTest','RhythmEngineTest','MidiScoreTest','ScorePlayerTest')){
 & (Join-Path $jdk 'bin/java.exe') -cp $unitClasses "com.zitan.fpga.matrix.$test"
 if($LASTEXITCODE -ne 0){throw "$test failed"}
}
$testRoot=Join-Path $PSScriptRoot 'build-native/ui-tests'
$classes=Join-Path $testRoot 'classes'
New-Item -ItemType Directory -Path $classes -Force | Out-Null
& (Join-Path $jdk 'bin/javac.exe') -encoding UTF-8 -source 8 -target 8 -cp "$androidJar;$(Join-Path $PSScriptRoot 'build-native/classes')" -d $classes (Join-Path $PSScriptRoot 'tests/ConsoleSmokeInstrumentation.java')
if($LASTEXITCODE -ne 0){throw 'Instrumentation compilation failed'}
$testClasses=@(Get-ChildItem $classes -File -Recurse -Filter '*.class' | ForEach-Object FullName)
& (Join-Path $tools 'd8.bat') --lib $androidJar --classpath (Join-Path $PSScriptRoot 'build-native/classes') --min-api 26 --output $testRoot @testClasses
if($LASTEXITCODE -ne 0){throw 'Instrumentation DEX failed'}
$unsigned=Join-Path $testRoot 'unsigned.apk'
& (Join-Path $tools 'aapt.exe') package -f -M (Join-Path $PSScriptRoot 'tests/AndroidManifest.xml') -I $androidJar -F $unsigned
if($LASTEXITCODE -ne 0){throw 'Test packaging failed'}
Push-Location $testRoot
try{& (Join-Path $tools 'aapt.exe') add $unsigned classes.dex;if($LASTEXITCODE -ne 0){throw 'Test DEX packaging failed'}}finally{Pop-Location}
$apk=Join-Path $testRoot 'instrumentation.apk'
& (Join-Path $tools 'apksigner.bat') sign --ks (Join-Path $PSScriptRoot 'debug.keystore') --ks-pass pass:android --key-pass pass:android --out $apk $unsigned
if($LASTEXITCODE -ne 0){throw 'Test signing failed'}
if($RunOnEmulator){
 $adb=Join-Path $sdk 'platform-tools/adb.exe'
 & $adb -s emulator-5556 install -r (Join-Path $PSScriptRoot 'dist/xianyu-native-v1.7.apk')
 if($LASTEXITCODE -ne 0){throw 'App install failed'}
 & $adb -s emulator-5556 install -r $apk
 if($LASTEXITCODE -ne 0){throw 'Test install failed'}
 $uiResult=@(& $adb -s emulator-5556 shell am instrument -w com.zitan.fpga.matrix.tests/com.zitan.fpga.matrix.ConsoleSmokeInstrumentation 2>&1)
 $uiText=$uiResult -join "`n"
 $uiText | Set-Content (Join-Path $testRoot 'instrumentation.log') -Encoding utf8
 Write-Output $uiText
 if($LASTEXITCODE -ne 0 -or $uiText -notmatch 'PASS:' -or $uiText -match 'FAIL:|Process crashed|INSTRUMENTATION_FAILED'){throw 'Android UI regression failed'}
 $sourceHashes=@{}
 foreach($file in @(Get-ChildItem (Join-Path $PSScriptRoot 'src') -File -Recurse)+@(Get-ChildItem (Join-Path $PSScriptRoot 'tests') -File -Recurse)){$sourceHashes[$file.FullName.Substring($PSScriptRoot.Length+1).Replace('\','/')]=(Get-FileHash -Algorithm SHA256 -LiteralPath $file.FullName).Hash.ToLowerInvariant()}
 [ordered]@{passed=$true;emulator_tested=$true;hardware_tested=$false;apk_sha256=(Get-FileHash -Algorithm SHA256 -LiteralPath (Join-Path $PSScriptRoot 'dist/xianyu-native-v1.7.apk')).Hash.ToLowerInvariant();inputs=$sourceHashes;ui_log=$uiText} | ConvertTo-Json -Depth 8 | Set-Content (Join-Path $PSScriptRoot 'dist/xianyu-native-verification.json') -Encoding utf8
}
