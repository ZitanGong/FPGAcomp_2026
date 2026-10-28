param([Parameter(Mandatory=$true)][string]$SdkRoot,[Parameter(Mandatory=$true)][string]$JdkPath)
# Compatibility entry point: current application is native Android.
& (Join-Path $PSScriptRoot 'build-native.ps1') -SdkRoot $SdkRoot -JdkPath $JdkPath
