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
    $root = Invoke-ReleaseGit rev-parse --show-toplevel
    if ([IO.Path]::GetFullPath($root) -ne $PWD.Path) { throw 'Expected a dedicated Git repository.' }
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
