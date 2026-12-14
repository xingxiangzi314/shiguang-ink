# Called from the Flutter project root. All Git operations are local.
function Invoke-ReleaseGit {
    & git @args
    if ($LASTEXITCODE) { throw "Git failed: $($args[0])" }
}

function Read-SigningProperties([string]$PropertiesPath) {
    $resolved = [IO.Path]::GetFullPath($PropertiesPath)
    if (-not (Test-Path -LiteralPath $resolved -PathType Leaf)) {
        throw "缺少本地签名配置：$resolved（请参考 backups/源码恢复指南.md 准备 signing.properties）"
    }
    $map = @{}
    foreach ($line in Get-Content -LiteralPath $resolved) {
        $trimmed = $line.Trim()
        if (-not $trimmed -or $trimmed.StartsWith('#')) { continue }
        $idx = $trimmed.IndexOf('=')
        if ($idx -le 0) { continue }
        $k = $trimmed.Substring(0, $idx).Trim()
        $v = $trimmed.Substring($idx + 1).Trim()
        $map[$k] = $v
    }
    foreach ($req in @('storeFile', 'storePassword', 'keyAlias', 'keyPassword')) {
        if (-not $map[$req]) { throw "签名配置缺少必填项 $req：$resolved" }
    }
    $storePath = if ([IO.Path]::IsPathRooted($map['storeFile'])) {
        $map['storeFile']
    } else {
        [IO.Path]::GetFullPath((Join-Path (Split-Path $resolved) $map['storeFile']))
    }
    if (-not (Test-Path -LiteralPath $storePath -PathType Leaf)) {
        throw "缺少签名密钥文件：$storePath"
    }
    return [pscustomobject]@{
        PropertiesPath = $resolved
        StoreFile      = $storePath
        StorePassword  = $map['storePassword']
        KeyAlias       = $map['keyAlias']
        KeyPassword    = $map['keyPassword']
    }
}

function Get-DisplayVersionFromSemVer([string]$SemVer) {
    if ($SemVer -notmatch '^(\d+)\.(\d+)\.(\d+)(-[a-z]\d+)?$') {
        throw "无法解析语义版本：$SemVer"
    }
    $major = $Matches[1]
    $minor = $Matches[2]
    $patch = $Matches[3]
    $suffix = if ($Matches[4]) { $Matches[4] } else { '' }
    if ($patch -eq '0') { return "$major.$minor$suffix" }
    return "$major.$minor.$patch$suffix"
}

function Get-ReleaseEnvironment($FlutterRoot, $JavaHome, $BuildTools, $KeyPath) {
    $sdk = Get-Content -Raw (Join-Path $FlutterRoot 'bin/cache/flutter.version.json') | ConvertFrom-Json
    return [ordered]@{
        flutter = $sdk.frameworkVersion; revision = $sdk.frameworkRevision
        engine = $sdk.engineRevision; dart = $sdk.dartSdkVersion
        java = @(Get-Content (Join-Path $JavaHome 'release') | Where-Object { $_ -match '^(JAVA_VERSION|IMPLEMENTOR|OS_ARCH)=' })
        gradle = Get-Content android/gradle/wrapper/gradle-wrapper.properties | Where-Object { $_ -match '^distributionUrl=' }
        signingBuildTools = $BuildTools
        android = @(Get-Content android/app/build.gradle | Where-Object { $_ -match '^\s*(applicationId|compileSdk|minSdk|targetSdk)\s' } | ForEach-Object { $_.Trim() })
        plugins = @(Get-Content android/settings.gradle | Where-Object { $_ -match ' version ' } | ForEach-Object { $_.Trim() })
        targets = 'android-arm,android-arm64'; mode = 'release'
        dependenciesSha256 = (Get-FileHash pubspec.lock).Hash
        signingKeySha256 = (Get-FileHash -LiteralPath $KeyPath).Hash
    }
}

function Start-ReleaseSnapshot($Archive, $Tag, [switch]$AllowAutoCommit) {
    # Git resolves Windows junctions to their physical path. Check the working tree root in Git.
    if ((Invoke-ReleaseGit rev-parse --is-inside-work-tree) -ne 'true' -or
        (Invoke-ReleaseGit rev-parse --show-prefix)) { throw 'Expected a dedicated Git repository.' }
    if ((Invoke-ReleaseGit -C $Archive rev-parse --is-bare-repository) -ne 'true') { throw 'Invalid local archive.' }
    if ((Invoke-ReleaseGit tag --list $Tag) -or (Invoke-ReleaseGit -C $Archive tag --list $Tag)) {
        throw "Existing release tag: $Tag"
    }
    if (Invoke-ReleaseGit ls-files -u) { throw 'Resolve merge conflicts before building.' }
    $paths = @(Invoke-ReleaseGit ls-files --cached --others --exclude-standard)
    if ($paths -match '(^|/)(signing/|\.env($|\.)|local\.properties$|key\.properties$|signing\.properties$)|\.(keystore|jks|p12|pem|pfx|key|dpapi|enc|apk|idsig)$') {
        throw 'Refusing to archive credentials or build artifacts.'
    }
    $dirty = @(Invoke-ReleaseGit status --porcelain --untracked-files=all)
    if ($dirty.Count -gt 0) {
        if (-not $AllowAutoCommit) {
            $preview = ($dirty | Select-Object -First 12) -join "`n  "
            throw "发布前请先按功能/修复提交并保持工作区干净（避免打包失败留下半成品提交）：`n  $preview"
        }
        Invoke-ReleaseGit add -A -- .
        if (Invoke-ReleaseGit diff --cached --name-only) {
            Invoke-ReleaseGit commit -q -m "Build source for $Tag" | Out-Host
        }
    }
    return Invoke-ReleaseGit rev-parse HEAD
}

function Save-ReleaseSnapshot($Archive, $Tag, $Commit, $EnvironmentInfo, $SignedFile, $Manifest) {
    if ((Invoke-ReleaseGit rev-parse HEAD) -ne $Commit -or (Invoke-ReleaseGit status --porcelain --untracked-files=all)) {
        throw 'Source changed during compilation. Rebuild from a stable checkout.'
    }
    $metadata = [ordered]@{
        tag = $Tag; commit = $Commit; createdUtc = [DateTime]::UtcNow.ToString('o')
        apkSha256 = (Get-FileHash -LiteralPath $SignedFile).Hash
        idsigSha256 = (Get-FileHash -LiteralPath "$SignedFile.idsig").Hash
        environment = $EnvironmentInfo
    } | ConvertTo-Json -Depth 5
    Invoke-ReleaseGit tag -a $Tag -m $metadata $Commit
    $ref = "refs/tags/$Tag"
    Invoke-ReleaseGit -C $Archive fetch --quiet --no-tags $PWD.Path ($ref + ':' + $ref)
    if ((Invoke-ReleaseGit -C $Archive rev-parse $ref) -ne (Invoke-ReleaseGit rev-parse $ref)) {
        throw 'Archive tag mismatch.'
    }
    [IO.File]::WriteAllText($Manifest, $metadata, [Text.UTF8Encoding]::new($false))
}

# Retire all verified superseded builds in the same app and major.minor series.
# Unverified historical APKs and cross-series latest builds are always preserved.
function Remove-PreviousRelease($Archive, $Apk) {
    $cleaned = @()
    $current = Get-Item -LiteralPath $Apk
    if ($current.Name -notmatch '^(拾光(?:极简)?)-(\d+\.\d+)(?:\.\d+)?(?:-[a-z]\d+)?-build(\d+)\.apk$') { return $cleaned }
    $app = $Matches[1]
    $series = [regex]::Escape($Matches[2])
    $build = [int]$Matches[3]
    $root = $current.Directory.Parent.FullName
    $meta = Get-Content -LiteralPath "$Apk.json" -Raw | ConvertFrom-Json
    $tag = 'release/' + $current.BaseName.Substring($app.Length + 1)
    if ($meta.tag -ne $tag -or
        (Invoke-ReleaseGit -C $Archive rev-parse "$tag^{commit}") -ne $meta.commit -or
        (Get-FileHash -LiteralPath $Apk).Hash -ne $meta.apkSha256 -or
        (Get-FileHash -LiteralPath "$Apk.idsig").Hash -ne $meta.idsigSha256) {
        throw 'New release verification failed.'
    }
    $prior = @(Invoke-ReleaseGit -C $Archive tag --list | ForEach-Object {
        if ($_ -match "^(release|snapshot)/($series(?:\.\d+)?(?:-[a-z]\d+)?)-build(\d+)$") {
            [pscustomobject]@{ Tag = $_; Version = $Matches[2]; Build = [int]$Matches[3] }
        }
    } | Sort-Object Build -Descending)
    if ($prior.Count -lt 2 -or $prior[0].Tag -ne $tag) { return $cleaned }

    for ($i = 1; $i -lt $prior.Count; $i++) {
        $old = $prior[$i]
        if ($old.Build -ge $build) { continue }
        $name = "$app-$($old.Version)-build$($old.Build).apk"
        $folder = Join-Path $root $old.Version
        $path = Join-Path $folder $name
        if (!(Test-Path -LiteralPath $path -PathType Leaf)) { continue }
        if ((Get-Item -LiteralPath $folder).LinkType -or (Get-Item -LiteralPath $path).LinkType) { continue }
        $hash = $null
        $expectedCommit = $null
        if ($old.Tag.StartsWith('release/')) {
            $previous = Invoke-ReleaseGit -C $Archive tag -l $old.Tag '--format=%(contents)' | Out-String | ConvertFrom-Json
            if ($previous.tag -ne $old.Tag) { continue }
            if ((Test-Path -LiteralPath "$path.idsig" -PathType Leaf) -and
                (Get-FileHash -LiteralPath "$path.idsig").Hash -ne $previous.idsigSha256) { continue }
            $hash = $previous.apkSha256
            $expectedCommit = $previous.commit
        } else {
            $csv = Join-Path (Split-Path $Archive) '历史安装包核对.csv'
            if (!(Test-Path -LiteralPath $csv -PathType Leaf)) { continue }
            $previous = Import-Csv -LiteralPath $csv | Where-Object { $_.APK -eq $name -and $_.Tag -eq $old.Tag } | Select-Object -First 1
            if (!$previous) { continue }
            $hash = $previous.SHA256
            $expectedCommit = $previous.Commit
        }
        if (!$hash -or !$expectedCommit -or (Get-FileHash -LiteralPath $path).Hash -ne $hash -or
            (Invoke-ReleaseGit -C $Archive rev-parse "$($old.Tag)^{commit}") -ne $expectedCommit) { continue }
        Remove-Item -LiteralPath $path
        if (Test-Path -LiteralPath "$path.idsig" -PathType Leaf) { Remove-Item -LiteralPath "$path.idsig" }
        Write-Host "已清理同系列已核实旧包：$name"
        $cleaned += [pscustomobject]@{
            Tag     = $old.Tag
            Version = $old.Version
            Build   = $old.Build
            Name    = $name
        }
    }
    return $cleaned
}
