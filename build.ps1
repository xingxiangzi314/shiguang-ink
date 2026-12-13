param(
    [string]$FlutterRoot = $env:FLUTTER_ROOT,
    [string]$SdkRoot = $env:ANDROID_HOME,
    [string]$JavaHome = $env:JAVA_HOME,
    [string]$BuildTools = '35.0.0',
    [string]$VersionName = '',
    [string]$ReleaseDirectory = (Join-Path (Split-Path $PSScriptRoot -Parent) '版本')
)
$ErrorActionPreference = 'Stop'
if (-not $FlutterRoot) { throw '请通过 -FlutterRoot 指定 Flutter SDK 目录。' }
if (-not $SdkRoot) { throw '请通过 -SdkRoot 指定 Android SDK 目录。' }
if (-not $JavaHome) { throw '请通过 -JavaHome 指定 JDK 17 或以上目录。' }
$flutter = Join-Path $FlutterRoot 'bin\flutter.bat'
$java = Join-Path $JavaHome 'bin\java.exe'
$signer = Join-Path $SdkRoot "build-tools\$BuildTools\lib\apksigner.jar"
$zipalign = Join-Path $SdkRoot "build-tools\$BuildTools\zipalign.exe"
$key = Join-Path $PSScriptRoot '..\..\outputs\FocusClock\signing\debug.keystore'
foreach ($required in @($flutter,$java,$signer,$zipalign,$key)) {
    if (-not (Test-Path -LiteralPath $required)) { throw "缺少构建文件：$required" }
}
$env:JAVA_HOME = $JavaHome
$env:ANDROID_HOME = $SdkRoot
$env:ANDROID_SDK_ROOT = $SdkRoot
$env:FLUTTER_ROOT = $FlutterRoot
$versionLine = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'pubspec.yaml') | Where-Object { $_ -match '^version:' } | Select-Object -First 1
if ($versionLine -notmatch '^version:\s*(\d+\.\d+\.\d+(?:-[a-z]\d+)?)\+(\d+)\s*$') { throw 'pubspec.yaml 版本格式应为 x.y.z-aN+构建号或 x.y.z+构建号' }
if (-not $VersionName) { $VersionName = $Matches[1] }
$buildNumber = $Matches[2]
if ($VersionName -notmatch '^\d+\.\d+(?:\.\d+)?(?:-[a-z]\d+)?$') { throw 'VersionName must be a valid display version, for example 2.2 or 2.2-a1.' }
$versionDirectory = Join-Path ([IO.Path]::GetFullPath($ReleaseDirectory)) $VersionName
$apkName = "拾光极简-$VersionName-build$buildNumber.apk"
$apk = Join-Path $versionDirectory $apkName
if ((Test-Path -LiteralPath $apk) -or (Test-Path -LiteralPath "$apk.idsig")) {
    throw "此构建已存在：$apk。请为新的发布递增构建号。"
}
$properties = 'flutter.sdk=' + $FlutterRoot.Replace('\','/') + "`nsdk.dir=" + $SdkRoot.Replace('\','/') + "`n"
[IO.File]::WriteAllText((Join-Path $PSScriptRoot 'android\local.properties'),$properties,[Text.UTF8Encoding]::new($false))
function Run-Checked { param([string]$Program,[string[]]$Arguments)
    & $Program @Arguments
    if ($LASTEXITCODE -ne 0) { throw "构建或验证失败，退出码 $LASTEXITCODE" }
}
Push-Location $PSScriptRoot
$staging = $null
$stagedApk = $null
try {
    Run-Checked $flutter @('pub','get','--offline')
    Run-Checked $flutter @('build','apk','--release','--target-platform','android-arm,android-arm64','--no-pub',"--build-name=$VersionName","--build-number=$buildNumber")
    $built = Join-Path $PSScriptRoot 'build\app\outputs\flutter-apk\app-release.apk'
    # Android's native tools on Windows can reject Chinese archive paths.
    $staging = Join-Path $PSScriptRoot ('build\apk-stage-' + [Guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Force -Path $staging | Out-Null
    $stagedApk = Join-Path $staging 'app-release.apk'
    # Sign a fresh aligned build; never generate or replace the existing upgrade key.
    Run-Checked $java @('-jar',$signer,'sign','--ks',$key,'--ks-key-alias','androiddebugkey','--ks-pass','pass:android','--key-pass','pass:android','--v4-signing-enabled','true','--out',$stagedApk,$built)
    Run-Checked $java @('-jar',$signer,'verify','--verbose','--print-certs','--v4-signature-file',"$stagedApk.idsig",$stagedApk)
    Run-Checked $zipalign @('-c','-P','16','4',$stagedApk)
    if (-not (Test-Path -LiteralPath "$stagedApk.idsig" -PathType Leaf)) { throw '未生成对应的 idsig。' }
    New-Item -ItemType Directory -Force -Path $versionDirectory | Out-Null
    Move-Item -LiteralPath "$stagedApk.idsig" -Destination "$apk.idsig"
    try {
        Move-Item -LiteralPath $stagedApk -Destination $apk
    } catch {
        Remove-Item -LiteralPath "$apk.idsig"
        throw
    }
    Write-Output "APK 已生成：$apk"
    Get-FileHash -LiteralPath $apk -Algorithm SHA256
} finally {
    if ($stagedApk) {
        foreach ($file in @($stagedApk, "$stagedApk.idsig")) {
            if (Test-Path -LiteralPath $file -PathType Leaf) { Remove-Item -LiteralPath $file }
        }
    }
    if ($staging -and (Test-Path -LiteralPath $staging) -and -not (Get-ChildItem -LiteralPath $staging -Force)) {
        Remove-Item -LiteralPath $staging
    }
    Pop-Location
}
