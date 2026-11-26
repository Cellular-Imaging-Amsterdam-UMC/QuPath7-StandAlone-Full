param(
    [string]$Version,
    [string]$JarPath
)

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..')).Path
$extensions = (Resolve-Path -LiteralPath (Join-Path $root 'QuPathExtensions/extensions')).Path
$assetPattern = '^qupath-ci-dl-segmentation-[0-9]+\.[0-9]+\.[0-9]+\.jar$'
$digest = $null
$url = $null

if ($JarPath) {
    $source = Get-Item -LiteralPath $JarPath
    $name = $source.Name
} else {
    $api = 'https://api.github.com/repos/Cellular-Imaging-Amsterdam-UMC/qupath-ci-dl-segmentation/releases'
    $tag = if ($Version) { "tags/$($Version -replace '^v?', 'v')" } else { 'latest' }
    $release = Invoke-RestMethod -Uri "$api/$tag"
    $assets = @($release.assets | Where-Object { $_.name -match $assetPattern })
    if ($assets.Count -ne 1) { throw "Expected one CI DL Segmentation JAR in $($release.html_url)." }
    $name = $assets[0].name
    $digest = $assets[0].digest
    $url = $assets[0].browser_download_url
}
if ($name -notmatch $assetPattern) { throw "Unexpected CI DL Segmentation JAR name: $name" }
$target = Join-Path $extensions $name
$staged = Join-Path $extensions ('.ci-dl-' + [guid]::NewGuid().ToString('N') + '.partial')
if (Test-Path -LiteralPath $target) {
    $current = (Get-FileHash -LiteralPath $target -Algorithm SHA256).Hash.ToLowerInvariant()
    if (($digest -and $digest -eq "sha256:$current") -or
            ($JarPath -and (Get-FileHash -LiteralPath $source.FullName -Algorithm SHA256).Hash -eq $current)) {
        Write-Host "[PASS] $name is already installed."
        exit 0
    }
}

try {
    if ($JarPath) {
        Copy-Item -LiteralPath $source.FullName -Destination $staged
    } else {
        Invoke-WebRequest -Uri $url -OutFile $staged
    }
    $hash = (Get-FileHash -LiteralPath $staged -Algorithm SHA256).Hash.ToLowerInvariant()
    if ($digest -and $digest -ne "sha256:$hash") { throw 'Downloaded extension checksum did not match GitHub.' }
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $zip = [IO.Compression.ZipFile]::OpenRead($staged)
    try {
        if ($null -eq $zip.GetEntry('qupath/ext/cidl/CiDeepLearningExtension.class')) {
            throw 'The JAR does not contain CI Deep Learning Segmentation.'
        }
    } finally {
        $zip.Dispose()
    }

    $old = @(Get-ChildItem -LiteralPath $extensions -File | Where-Object { $_.Name -match $assetPattern })
    $retired = Join-Path $root ('dist/retired-ci-dl/' + [guid]::NewGuid().ToString('N'))
    if ($old.Count) { New-Item -ItemType Directory -Path $retired -Force | Out-Null }
    $moved = [Collections.Generic.List[string]]::new()
    try {
        foreach ($file in $old) {
            Move-Item -LiteralPath $file.FullName -Destination (Join-Path $retired $file.Name)
            $moved.Add($file.Name)
        }
        [IO.File]::Move($staged, $target)
    } catch {
        foreach ($oldName in $moved) {
            Move-Item -LiteralPath (Join-Path $retired $oldName) -Destination (Join-Path $extensions $oldName)
        }
        throw
    }
    Write-Host "[PASS] Installed $target"
} finally {
    if (Test-Path -LiteralPath $staged -PathType Leaf) { [IO.File]::Delete($staged) }
}
