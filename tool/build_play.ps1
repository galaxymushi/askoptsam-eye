# Builds the Google Play bundle for AskOptSam.
#
#   powershell -ExecutionPolicy Bypass -File tool/build_play.ps1        # AAB for Play (default)
#   powershell -ExecutionPolicy Bypass -File tool/build_play.ps1 -Apk   # APK for a direct download
#
# Play-specific behaviour baked into this build:
#   UPDATE_CHANNEL=play  -> the in-app GitHub self-updater is disabled,
#                           because Play policy requires updates to come
#                           from Play itself.
#   --obfuscate          -> Dart symbols are stripped; the mapping is kept in
#                           build/symbols/play so Play can deobfuscate
#                           crash reports (upload it with the release).
#
# The bundle is signed with android/key.properties when that file exists.
# Without it Gradle falls back to the debug key: such a bundle must never be
# uploaded to Play.

param(
    [switch]$Apk
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot

if (-not (Test-Path (Join-Path $root 'android/key.properties'))) {
    Write-Warning 'android/key.properties not found - the build will be signed with the DEBUG key and cannot be uploaded to Play.'
}

$common = @(
    '--release',
    '--obfuscate',
    '--split-debug-info=build/symbols/play',
    '--dart-define=UPDATE_CHANNEL=play'
)

Push-Location $root
try {
    if ($Apk) {
        flutter build apk @common
        Write-Host 'APK: build/app/outputs/flutter-apk/app-release.apk'
    }
    else {
        flutter build appbundle @common
        Write-Host 'AAB: build/app/outputs/bundle/release/app-release.aab'
        Write-Host 'Symbols: build/symbols/play  (upload with the release)'
    }
}
finally {
    Pop-Location
}
