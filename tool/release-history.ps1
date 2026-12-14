# Called from the Flutter project root. All Git operations are local.
function Invoke-ReleaseGit {
    & git @args
    if ($LASTEXITCODE) { throw "Git failed: $($args[0])" }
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

function Start-ReleaseSnapshot($Archive, $Tag) {
    # Git resolves Windows junctions to their physical path. Check the working tree root in Git.
    if ((Invoke-ReleaseGit rev-parse --is-inside-work-tree) -ne 'true' -or
        (Invoke-ReleaseGit rev-parse --show-prefix)) { throw 'Expected a dedicated Git repository.' }
    if ((Invoke-ReleaseGit -C $Archive rev-parse --is-bare-repository) -ne 'true') { throw 'Invalid local archive.' }
    if ((Invoke-ReleaseGit tag --list $Tag) -or (Invoke-ReleaseGit -C $Archive tag --list $Tag)) {
        throw "Existing release tag: $Tag"
    }
    if (Invoke-ReleaseGit ls-files -u) { throw 'Resolve merge conflicts before building.' }
    $paths = @(Invoke-ReleaseGit ls-files --cached --others --exclude-standard)
    if ($paths -match '(^|/)(signing/|\.env($|\.)|local\.properties$|key\.properties$)|\.(keystore|jks|p12|pem|pfx|key|apk|idsig)$') {
        throw 'Refusing to archive credentials or build artifacts.'
    }
    Invoke-ReleaseGit add -A -- .
    if (Invoke-ReleaseGit diff --cached --name-only) {
        Invoke-ReleaseGit commit -q -m "Build source for $Tag" | Out-Host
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

# Only retire the immediately preceding build of this app and major.minor series.
function Remove-PreviousRelease($Archive, $Apk) {
    $current = Get-Item -LiteralPath $Apk
    if ($current.Name -notmatch '^(拾光(?:极简)?)-(\d+\.\d+)(?:\.\d+)?(?:-[a-z]\d+)?-build(\d+)\.apk$') { return }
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
    $prior = Invoke-ReleaseGit -C $Archive tag --list | ForEach-Object {
        if ($_ -match "^(release|snapshot)/($series(?:\.\d+)?(?:-[a-z]\d+)?)-build(\d+)$") {
            [pscustomobject]@{Tag=$_; Version=$Matches[2]; Build=[int]$Matches[3]}
        }
    } | Sort-Object Build -Descending
    if ($prior[0].Tag -ne $tag -or $prior.Count -lt 2) { return }
    $old = $prior[1]
    if ($old.Build -ge $build) { return }
    $name = "$app-$($old.Version)-build$($old.Build).apk"
    $folder = Join-Path $root $old.Version
    $path = Join-Path $folder $name
    if (!(Test-Path -LiteralPath $path -PathType Leaf)) { return }
    if ((Get-Item -LiteralPath $folder).LinkType -or (Get-Item -LiteralPath $path).LinkType) { return }
    if ($old.Tag.StartsWith('release/')) {
        $previous = Invoke-ReleaseGit -C $Archive tag -l $old.Tag '--format=%(contents)' | Out-String | ConvertFrom-Json
        if ($previous.tag -ne $old.Tag -or (Get-FileHash -LiteralPath "$path.idsig").Hash -ne $previous.idsigSha256) { return }
        $hash = $previous.apkSha256
    } else {
        $csv = Join-Path (Split-Path $Archive) '历史安装包核对.csv'
        $previous = Import-Csv -LiteralPath $csv | Where-Object { $_.APK -eq $name -and $_.Tag -eq $old.Tag }
        $hash = $previous.SHA256
    }
    if (!$hash -or (Get-FileHash -LiteralPath $path).Hash -ne $hash -or
        (Invoke-ReleaseGit -C $Archive rev-parse "$($old.Tag)^{commit}") -ne $previous.commit) { return }
    Remove-Item -LiteralPath $path
    if (Test-Path -LiteralPath "$path.idsig" -PathType Leaf) { Remove-Item -LiteralPath "$path.idsig" }
    Write-Output "已清理上一构建：$name"
}
