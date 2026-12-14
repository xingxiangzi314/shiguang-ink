param(
    [string]$FlutterRoot = $env:FLUTTER_ROOT,
    [string]$SdkRoot = $env:ANDROID_HOME,
    [string]$JavaHome = $env:JAVA_HOME,
    [string]$BuildTools = '35.0.0',
    [string]$VersionName = '',
    [switch]$Rebuild,
    [switch]$AllowAutoCommit,
    [switch]$SkipReleaseNotes,
    [string]$ReleaseDirectory = (Join-Path $PSScriptRoot '..\..\outputs\版本\极简')
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'tool/release-history.ps1')
$archive = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\..\backups\release-history\ink.git'))
if (-not $FlutterRoot) { throw '请通过 -FlutterRoot 指定 Flutter SDK 目录。' }
if (-not $SdkRoot) { throw '请通过 -SdkRoot 指定 Android SDK 目录。' }
if (-not $JavaHome) { throw '请通过 -JavaHome 指定 JDK 17 或以上目录。' }
$flutter = Join-Path $FlutterRoot 'bin\flutter.bat'
$java = Join-Path $JavaHome 'bin\java.exe'
$signer = Join-Path $SdkRoot "build-tools\$BuildTools\lib\apksigner.jar"
$zipalign = Join-Path $SdkRoot "build-tools\$BuildTools\zipalign.exe"
$signing = Read-SigningProperties (Join-Path $PSScriptRoot '..\..\outputs\FocusClock\signing\signing.properties')
$key = $signing.StoreFile
foreach ($required in @($flutter, $java, $signer, $zipalign, $key)) {
    if (-not (Test-Path -LiteralPath $required)) { throw "缺少构建文件：$required" }
}
$env:JAVA_HOME = $JavaHome
$env:ANDROID_HOME = $SdkRoot
$env:ANDROID_SDK_ROOT = $SdkRoot
$env:FLUTTER_ROOT = $FlutterRoot

$versionLine = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'pubspec.yaml') | Where-Object { $_ -match '^version:' } | Select-Object -First 1
if ($versionLine -notmatch '^version:\s*(\d+\.\d+\.\d+(?:-[a-z]\d+)?)\+(\d+)\s*$') {
    throw 'pubspec.yaml 版本格式应为 x.y.z-aN+构建号或 x.y.z+构建号'
}
$semVer = $Matches[1]
$buildNumber = $Matches[2]
$derivedDisplay = Get-DisplayVersionFromSemVer $semVer
if (-not $VersionName) {
    $VersionName = $derivedDisplay
} elseif (-not $Rebuild -and $VersionName -ne $derivedDisplay) {
    throw "外显版本 ($VersionName) 与 pubspec.yaml ($semVer -> $derivedDisplay) 不一致，请先使用 work/Bump-Version.ps1 更新版本。"
}
if ($VersionName -notmatch '^\d+\.\d+(?:\.\d+)?(?:-[a-z]\d+)?$') {
    throw 'VersionName must be a valid display version, for example 2.2 or 2.2-a1.'
}

$versionDirectory = Join-Path ([IO.Path]::GetFullPath($ReleaseDirectory)) $VersionName
$apkName = "拾光极简-$VersionName-build$buildNumber.apk"
$apk = Join-Path $versionDirectory $apkName
$tag = "release/$VersionName-build$buildNumber"
$manifest = "$apk.json"
if (Test-Path -LiteralPath $manifest) { throw "已有构建记录：$manifest" }
if (!$Rebuild -and !(Test-Path -LiteralPath $archive)) {
    Invoke-ReleaseGit init --quiet --bare $archive
}
if ((Test-Path -LiteralPath $apk) -or (Test-Path -LiteralPath "$apk.idsig")) {
    throw "此构建已存在：$apk。请为新的发布递增构建号。"
}

$properties = 'flutter.sdk=' + $FlutterRoot.Replace('\', '/') + "`nsdk.dir=" + $SdkRoot.Replace('\', '/') + "`n"
[IO.File]::WriteAllText((Join-Path $PSScriptRoot 'android\local.properties'), $properties, [Text.UTF8Encoding]::new($false))

function Run-Checked { param([string]$Program, [string[]]$Arguments)
    & $Program @Arguments
    if ($LASTEXITCODE -ne 0) { throw "构建或验证失败，退出码 $LASTEXITCODE" }
}

Push-Location $PSScriptRoot
$staging = $null
$stagedApk = $null
$verified = $false
try {
    Run-Checked $flutter @('pub', 'get', '--offline')
    Run-Checked $flutter @('analyze', '--no-pub')
    $testRunner = Join-Path $PSScriptRoot '..\Test-Shiguang.ps1'
    if ($env:SHIGUANG_BUILD_ROOT -and (Test-Path -LiteralPath $testRunner)) {
        & $testRunner -Project ink
    } else {
        Run-Checked $flutter @('test', '--no-pub')
    }
    foreach ($check in @('test_repository_native', 'test_ctdp_native', 'test_heatmap_native', 'test_widget_configuration', 'check_static_launcher', 'test_haptics_native')) {
        Run-Checked 'python' @("tool/$check.py")
    }
    if (!$Rebuild) {
        $environmentInfo = Get-ReleaseEnvironment $FlutterRoot $JavaHome $BuildTools $key
        $commit = Start-ReleaseSnapshot $archive $tag -AllowAutoCommit:$AllowAutoCommit
    }
    Run-Checked $flutter @(
        'build', 'apk', '--release',
        '--target-platform', 'android-arm,android-arm64',
        '--no-pub',
        "--build-name=$VersionName",
        "--build-number=$buildNumber",
        "--dart-define=SHIGUANG_VERSION=$VersionName"
    )
    $built = Join-Path $PSScriptRoot 'build\app\outputs\flutter-apk\app-release.apk'
    # Android's native tools on Windows can reject Chinese archive paths.
    $staging = Join-Path $PSScriptRoot ('build\apk-stage-' + [Guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Force -Path $staging | Out-Null
    $stagedApk = Join-Path $staging 'app-release.apk'
    # Sign a fresh aligned build; never generate or replace the existing upgrade key.
    Run-Checked $java @(
        '-jar', $signer, 'sign',
        '--ks', $key,
        '--ks-key-alias', $signing.KeyAlias,
        '--ks-pass', "pass:$($signing.StorePassword)",
        '--key-pass', "pass:$($signing.KeyPassword)",
        '--v4-signing-enabled', 'true',
        '--out', $stagedApk, $built
    )
    Run-Checked $java @('-jar', $signer, 'verify', '--verbose', '--print-certs', '--v4-signature-file', "$stagedApk.idsig", $stagedApk)
    Run-Checked $zipalign @('-c', '-P', '16', '4', $stagedApk)
    if (-not (Test-Path -LiteralPath "$stagedApk.idsig" -PathType Leaf)) { throw '未生成对应的 idsig。' }
    $verified = $true
    New-Item -ItemType Directory -Force -Path $versionDirectory | Out-Null
    if (!$Rebuild) {
        Save-ReleaseSnapshot $archive $tag $commit $environmentInfo $stagedApk $manifest
    }
    Move-Item -LiteralPath "$stagedApk.idsig" -Destination "$apk.idsig"
    try {
        Move-Item -LiteralPath $stagedApk -Destination $apk
    } catch {
        Move-Item -LiteralPath "$apk.idsig" -Destination "$stagedApk.idsig"
        throw
    }
    $cleaned = @()
    if (!$Rebuild) {
        try { $cleaned = @(Remove-PreviousRelease $archive $apk) }
        catch { Write-Warning "未完成旧包清理：$_" }
        $syncScript = Join-Path $PSScriptRoot '..\Sync-ReleaseNotes.ps1'
        if (-not $SkipReleaseNotes -and (Test-Path -LiteralPath $syncScript -PathType Leaf)) {
            $cleanedTags = @($cleaned | ForEach-Object { $_.Tag })
            try {
                & $syncScript -Project ink -VersionName $VersionName -BuildNumber ([int]$buildNumber) -CleanedTags $cleanedTags -ArchivePreviews
            } catch {
                Write-Warning "自动同步更新说明或预览失败：$_"
            }
        }
    }
    Write-Output "APK 已生成：$apk"
    Get-FileHash -LiteralPath $apk -Algorithm SHA256
} finally {
    if ($verified -and (Test-Path -LiteralPath $stagedApk)) {
        Write-Warning "发布未完成，已保留签名产物：$staging"
    } elseif ($stagedApk) {
        foreach ($file in @($stagedApk, "$stagedApk.idsig")) {
            if (Test-Path -LiteralPath $file -PathType Leaf) { Remove-Item -LiteralPath $file }
        }
    }
    if ($staging -and (Test-Path -LiteralPath $staging) -and -not (Get-ChildItem -LiteralPath $staging -Force)) {
        Remove-Item -LiteralPath $staging
    }
    Pop-Location
}
